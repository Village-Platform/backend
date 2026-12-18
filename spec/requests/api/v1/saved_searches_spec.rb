require "rails_helper"

# نبهني: saved real estate searches, and the push when a matching listing is approved.
RSpec.describe "Saved searches", type: :request do
  include ActiveJob::TestHelper

  let(:user) { create(:user) }
  let(:reviewer) { create(:user, :super_admin) }
  let(:flats) { real_estate_category("flat") }

  def create_search(**overrides)
    params = { category_id: flats.id, label: "شقة للإيجار", filters: { deal_type: "rent", rooms: "2,3", max_price: 2500 } }.merge(overrides)
    post "/api/v1/me/saved_searches", params: { saved_search: params }, headers: auth_headers(user), as: :json
  end

  def approve(listing)
    perform_enqueued_jobs(only: SavedSearchMatchJob) { Listings::Review.approve(listing:, reviewer:) }
  end

  def matching_flat(**attrs) = create(:listing, :flat, title: "شقة أوضتين للإيجار", **attrs)
  def pushes = user.notifications.where(kind: %w[ saved_search_match saved_search_matches ]).order(:id)

  describe "managing" do
    it "saves the current filters with a summary line" do
      create_search

      expect(response).to have_http_status(:created)
      expect(json["data"]).to include(
        "label" => "شقة للإيجار", "summary" => "٢–٣ أوض · لحد ٢٬٥٠٠ ج", "is_enabled" => true, "new_matches_count" => 0,
        "filters" => { "deal_type" => "rent", "rooms" => "2,3", "max_price" => "2500" }
      )
      expect(json.dig("data", "category", "key")).to eq("flat")
    end

    it "names it after the sub-type and the deal when no label is given" do
      create_search(label: nil, category_id: real_estate_category("farm_land").id,
                    filters: { deal_type: "sale", max_area: "12", area_unit: "qirat", irrigation: "canal" })

      expect(json["data"]).to include("label" => "أرض زراعية للبيع", "summary" => "لحد ١٢ قيراط · ري ترعة")
    end

    it "refuses filters the market does not know, and categories outside real estate" do
      create_search(filters: { furnishing: "palace" })
      expect(response).to have_http_status(:bad_request)

      create_search(category_id: create(:listing_category).id, filters: {})
      expect(json.dig("error", "details", "category")).to eq([ "التنبيهات متاحة لقسم العقارات بس" ])
    end

    it "keeps ten per user" do
      10.times { create_search }
      create_search

      expect(response).to have_http_status(:forbidden)
      expect(json.dig("error", "code")).to eq("saved_search_limit")
    end

    it "lists, switches off, renames and deletes them" do
      create_search
      id = json.dig("data", "id")

      patch "/api/v1/me/saved_searches/#{id}", params: { saved_search: { is_enabled: false, label: "شقق" } }, headers: auth_headers(user), as: :json
      expect(json["data"]).to include("is_enabled" => false, "label" => "شقق")

      get "/api/v1/me/saved_searches", headers: auth_headers(user)
      expect(json["data"].map { _1["id"] }).to eq([ id ])

      delete "/api/v1/me/saved_searches/#{id}", headers: auth_headers(user)
      expect(response).to have_http_status(:no_content)
      expect(user.saved_searches).to be_empty
    end

    it "is the owner's alone" do
      create_search
      id = json.dig("data", "id")

      patch "/api/v1/me/saved_searches/#{id}", params: { saved_search: { is_enabled: false } }, headers: auth_headers(create(:user)), as: :json
      expect(response).to have_http_status(:not_found)
    end

    it "counts the matches approved since the user last opened it" do
      create_search
      id = json.dig("data", "id")
      travel_to(1.minute.from_now) do
        approve(matching_flat)
        approve(matching_flat)
        approve(create(:listing, :flat, price: 9000)) # too expensive
      end

      get "/api/v1/me/saved_searches", headers: auth_headers(user)
      expect(json.dig("data", 0, "new_matches_count")).to eq(2)

      travel_to(2.minutes.from_now) do
        post "/api/v1/me/saved_searches/#{id}/open", headers: auth_headers(user)
        expect(json["data"]).to include("new_matches_count" => 0)
      end
    end
  end

  describe "the push" do
    before { create_search }

    it "tells the user about a matching listing when it is approved" do
      approve(matching_flat)

      expect(pushes.map(&:body)).to eq([ "إعلان جديد يناسب تنبيه «شقة للإيجار»: شقة أوضتين للإيجار" ])
      expect(pushes.first.data).to include("screen" => "saved_search", "id" => user.saved_searches.first.id.to_s)
    end

    it "says nothing about listings that do not match, the user's own, or with the search off" do
      approve(create(:listing, :flat, price: 9000))
      approve(create(:listing, :farm_land))
      approve(matching_flat(owner: user))
      user.saved_searches.first.update!(is_enabled: false)
      approve(matching_flat)

      expect(pushes).to be_empty
    end

    it "matches a search on the whole section against every sub-type" do
      create_search(label: "أي عقار", category_id: real_estate_category.id, filters: {})

      farm = create(:listing, :farm_land)
      approve(farm)

      expect(pushes.map(&:body)).to eq([ "إعلان جديد يناسب تنبيه «أي عقار»: #{farm.title}" ])
    end

    it "sends at most one push an hour, and the rest in one push when the hour is over" do
      approve(matching_flat(title: "أول شقة"))
      travel_to(10.minutes.from_now) { approve(matching_flat(title: "تاني شقة")) }
      travel_to(20.minutes.from_now) { approve(matching_flat(title: "تالت شقة")) }

      expect(pushes.count).to eq(1)
      expect(enqueued_jobs.count { _1["job_class"] == "SavedSearchDigestJob" }).to eq(1)

      travel_to(61.minutes.from_now) { perform_enqueued_jobs(only: SavedSearchDigestJob) }

      expect(pushes.map(&:body)).to eq([
        "إعلان جديد يناسب تنبيه «شقة للإيجار»: أول شقة",
        "إعلانين جداد تناسب تنبيه «شقة للإيجار»"
      ])
      expect(user.saved_searches.first.pending_since).to be_nil
    end

    it "sends the single listing when only one waited, and nothing when it left the market" do
      approve(matching_flat(title: "أول شقة"))
      waiting = matching_flat(title: "تاني شقة")
      travel_to(5.minutes.from_now) { approve(waiting) }

      travel_to(61.minutes.from_now) { perform_enqueued_jobs(only: SavedSearchDigestJob) }
      expect(pushes.last.body).to eq("إعلان جديد يناسب تنبيه «شقة للإيجار»: تاني شقة")

      travel_to(70.minutes.from_now) do
        third = matching_flat(title: "تالت شقة")
        approve(third)
        third.update!(status: :rented, rented_at: Time.current) # off the market before the hour is over
      end
      travel_to(130.minutes.from_now) { perform_enqueued_jobs(only: SavedSearchDigestJob) }
      expect(pushes.count).to eq(2)
    end

    it "never pushes the same listing twice" do
      listing = matching_flat
      approve(listing)
      perform_enqueued_jobs(only: SavedSearchMatchJob) { SavedSearchMatchJob.perform_later(listing.id) }

      expect(pushes.count).to eq(1)
      expect(user.saved_searches.first.pending_since).to be_nil
    end

    it "ignores an edited listing approved again: no push, the hour is not used up, not counted twice" do
      listing = matching_flat(title: "أول شقة")
      approve(listing)
      search = user.saved_searches.first
      pushed_at = search.reload.last_notified_at

      travel_to(30.minutes.from_now) do
        listing.update!(status: :pending) # edited, back to review
        approve(listing)
      end

      expect(search.reload).to have_attributes(last_notified_at: pushed_at, pending_since: nil)
      expect(enqueued_jobs.count { _1["job_class"] == "SavedSearchDigestJob" }).to eq(0)
      get "/api/v1/me/saved_searches", headers: auth_headers(user)
      expect(json.dig("data", 0, "new_matches_count")).to eq(1)
    end

    it "keeps the matches that waited when the search is switched off and on again" do
      search = user.saved_searches.first
      approve(matching_flat(title: "أول شقة"))
      travel_to(10.minutes.from_now) { approve(matching_flat(title: "تاني شقة")) }
      travel_to(20.minutes.from_now) { search.reload.update!(is_enabled: false) }
      expect(search.reload.pending_since).to be_nil

      travel_to(40.minutes.from_now) do
        search.update!(is_enabled: true)
        approve(matching_flat(title: "تالت شقة"))
      end
      travel_to(61.minutes.from_now) { perform_enqueued_jobs(only: SavedSearchDigestJob) }

      expect(pushes.last.body).to eq("إعلان جديد يناسب تنبيه «شقة للإيجار»: تالت شقة")
    end

    it "sends the waiting matches with the next one when the digest runs late" do
      approve(matching_flat(title: "أول شقة"))
      travel_to(10.minutes.from_now) { approve(matching_flat(title: "تاني شقة")) }
      clear_enqueued_jobs # the digest never ran

      travel_to(70.minutes.from_now) { approve(matching_flat(title: "تالت شقة")) }

      expect(pushes.map(&:body)).to eq([
        "إعلان جديد يناسب تنبيه «شقة للإيجار»: أول شقة",
        "إعلانين جداد تناسب تنبيه «شقة للإيجار»"
      ])
    end

    it "stops with the account" do
      Users::DeleteAccount.call(user:)
      approve(matching_flat)

      expect(SavedSearch.where(user:)).to be_empty
      expect(Notification.where(kind: "saved_search_match")).to be_empty
    end
  end
end
