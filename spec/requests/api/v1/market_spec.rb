require "rails_helper"

RSpec.describe "Marketplace browsing API", type: :request do
  let(:user) { create(:user) }
  let(:guest_headers) { { "Authorization" => "Bearer #{JsonWebToken.encode({ typ: 'guest' })}" } }

  def ids = json["data"].map { _1["id"] }

  describe "GET /api/v1/listing_categories" do
    it "lists the active categories in order" do
      second = create(:listing_category, position: 2)
      first = create(:listing_category, position: 1)
      create(:listing_category, position: 0, active: false)

      get "/api/v1/listing_categories", headers: guest_headers

      expect(response).to have_http_status(:ok)
      expect(ids).to eq([ first.id, second.id ])
      # The keys old app versions read are all still there; real estate added the rest.
      expect(json["data"].first.keys).to include("id", "name", "icon", "position")
      expect(json["data"].first.keys - %w[ id name icon position ]).to contain_exactly("key", "parent_id", "max_images", "sub_types")
    end
  end

  describe "GET /api/v1/listings" do
    it "shows only active, unexpired listings, newest first" do
      older = create(:listing, :active, created_at: 2.days.ago)
      newer = create(:listing, :active)
      create(:listing)
      create(:listing, :rejected)
      create(:listing, :sold)
      create(:listing, :expired)
      create(:listing, :active, expires_at: 1.minute.ago)
      create(:listing, :active).destroy

      get "/api/v1/listings", headers: guest_headers

      expect(response).to have_http_status(:ok)
      expect(ids).to eq([ newer.id, older.id ])
      expect(json["meta"]).to include("total" => 2, "per_page" => 20)
    end

    it "does not list the user's own pending listings either" do
      create(:listing, owner: user)

      get "/api/v1/listings", headers: auth_headers(user)

      expect(json["data"]).to be_empty
    end

    it "returns the list fields and never the seller's phone" do
      listing = create(:listing, :active, location_note: "جنب المدرسة")

      get "/api/v1/listings", headers: auth_headers(user)

      item = json["data"].sole
      expect(item.keys).to include("id", "title", "price", "price_type", "condition", "cover_thumb_url",
                                   "category", "location_note", "created_at", "is_favorite")
      # Added for real estate; empty or null outside it (total_price is the price).
      expect(item).to include("deal_type" => nil, "facts" => [], "area_display" => [], "total_price" => 1500,
                              "price_text" => "١٬٥٠٠ ج", "is_inspected" => false)
      expect(item["category"]["name"]).to eq(listing.category.name)
      expect(item["cover_thumb_url"]).to start_with("/rails/active_storage/representations/proxy/")
      expect(response.body).not_to include(listing.owner.phone)
    end

    it "finds تلاجه for a title spelled تلاجة, and the other way round" do
      fridge = create(:listing, :active, title: "تلاجة توشيبا")
      heater = create(:listing, :active, title: "سخان", description: "إستعمال خفيف، بحالة مُمتازة")
      create(:listing, :active, title: "غسالة")

      get "/api/v1/listings", params: { q: "تلاجه" }, headers: guest_headers
      expect(ids).to eq([ fridge.id ])

      get "/api/v1/listings", params: { q: "استعمال ممتازه" }, headers: guest_headers
      expect(ids).to eq([ heater.id ])

      create(:listing, :active, title: "عجل بلدي تلاجه")
      get "/api/v1/listings", params: { q: "تلاجة" }, headers: guest_headers
      expect(json["data"].size).to eq(2)
    end

    it "searches the description too, and needs every word" do
      phone = create(:listing, :active, title: "موبايل", description: "سامسونج A52 بالكرتونة")
      create(:listing, :active, title: "موبايل ايفون")

      get "/api/v1/listings", params: { q: "موبايل سامسونج" }, headers: guest_headers

      expect(ids).to eq([ phone.id ])
    end

    it "filters by category, condition and price type" do
      category = create(:listing_category)
      match = create(:listing, :active, category:, condition: :new, price_type: :negotiable)
      create(:listing, :active, category:, condition: :used)
      create(:listing, :active, condition: :new, price_type: :negotiable)

      get "/api/v1/listings", params: { category_id: category.id, condition: "new", price_type: "negotiable" },
                              headers: guest_headers

      expect(ids).to eq([ match.id ])
    end

    it "filters and sorts by price, counting a free item as 0" do
      free = create(:listing, :active, :free)
      cheap = create(:listing, :active, price: 100)
      mid = create(:listing, :active, price: 500)
      dear = create(:listing, :active, price: 5000)

      get "/api/v1/listings", params: { max_price: 500, sort: "price_desc" }, headers: guest_headers
      expect(ids).to eq([ mid.id, cheap.id, free.id ])

      get "/api/v1/listings", params: { min_price: 200, sort: "price_asc" }, headers: guest_headers
      expect(ids).to eq([ mid.id, dear.id ])
    end

    it "pages 20 at a time" do
      create_list(:listing, 21, :active)

      get "/api/v1/listings", params: { page: 2 }, headers: guest_headers

      expect(json["data"].size).to eq(1)
      expect(json["meta"]).to include("page" => 2, "total" => 21, "total_pages" => 2)
    end

    it "answers 400 to an unknown filter value" do
      %w[ condition=broken price_type=barter sort=random min_price=cheap ].each do |query|
        get "/api/v1/listings?#{query}", headers: guest_headers
        expect(response).to have_http_status(:bad_request), query
      end
    end

    it "marks the current user's favorites" do
      saved = create(:listing, :active)
      other = create(:listing, :active)
      create(:favorite, user:, favoritable: saved)

      get "/api/v1/listings", headers: auth_headers(user)

      favorites = json["data"].to_h { [ _1["id"], _1["is_favorite"] ] }
      expect(favorites).to eq(saved.id => true, other.id => false)
    end
  end

  describe "GET /api/v1/listings/:id" do
    let(:seller) { create(:user, name: "محمود حسن علي", phone: "01012345678", created_at: Time.zone.local(2026, 1, 5)) }
    let(:listing) { create(:listing, :active, owner: seller, images_count: 3, description: "حالتها ممتازة") }

    it "shows the details, the seller and the contact to a signed-in user" do
      create(:listing, :active, owner: seller)
      create(:listing, owner: seller)

      get "/api/v1/listings/#{listing.id}", headers: auth_headers(user)

      expect(response).to have_http_status(:ok)
      data = json["data"]
      expect(data).to include("id" => listing.id, "description" => "حالتها ممتازة", "status" => "active",
                              "mine" => false, "is_favorite" => false)
      expect(data["images"].map { _1["position"] }).to eq([ 0, 1, 2 ])
      expect(data["images"].first.keys).to include("url", "thumb_url")
      expect(data["seller"]).to eq("id" => seller.id, "first_name" => "محمود", "verified" => false, "member_since" => "2026-01-05",
                                   "active_listings_count" => 2)
      expect(data["contact"]).to eq("phone" => "01012345678", "whatsapp_link" => "https://wa.me/201012345678")
    end

    it "keeps a name prefix with the seller's first name" do
      seller.update!(name: "أبو علي السيد")

      get "/api/v1/listings/#{listing.id}", headers: auth_headers(user)

      expect(json.dig("data", "seller", "first_name")).to eq("أبو علي")
    end

    it "hides the contact from guests" do
      get "/api/v1/listings/#{listing.id}", headers: guest_headers

      expect(response).to have_http_status(:ok)
      expect(json.dig("data", "contact")).to be_nil
      expect(response.body).not_to include(seller.phone)
    end

    it "hides listings that are not in the market from everyone but the owner" do
      pending_listing = create(:listing, owner: seller)
      expired = create(:listing, :expired, owner: seller)

      [ pending_listing, expired ].each do |hidden|
        get "/api/v1/listings/#{hidden.id}", headers: auth_headers(user)
        expect(response).to have_http_status(:not_found)
      end

      get "/api/v1/listings/#{pending_listing.id}", headers: auth_headers(seller)
      expect(response).to have_http_status(:ok)
      expect(json["data"]).to include("status" => "pending", "mine" => true)
    end
  end

  describe "favorites" do
    let(:listing) { create(:listing, :active) }

    it "adds, lists and removes a favorite, idempotently" do
      2.times { post "/api/v1/listings/#{listing.id}/favorite", headers: auth_headers(user) }
      expect(response).to have_http_status(:ok)
      expect(json["data"]).to eq("listing_id" => listing.id, "is_favorite" => true)
      expect(user.favorites.count).to eq(1)

      get "/api/v1/listings/#{listing.id}", headers: auth_headers(user)
      expect(json.dig("data", "is_favorite")).to be(true)

      get "/api/v1/me/favorites", headers: auth_headers(user)
      expect(ids).to eq([ listing.id ])
      expect(json["data"].sole["is_favorite"]).to be(true)

      2.times { delete "/api/v1/listings/#{listing.id}/favorite", headers: auth_headers(user) }
      expect(response).to have_http_status(:ok)
      expect(json["data"]).to eq("listing_id" => listing.id, "is_favorite" => false)
      expect(user.favorites).to be_empty
    end

    it "lists only favorites still in the market, most recently saved first" do
      first = create(:listing, :active)
      second = create(:listing, :active)
      gone = create(:listing, :active)
      create(:favorite, user:, favoritable: first, created_at: 2.days.ago)
      create(:favorite, user:, favoritable: second, created_at: 1.day.ago)
      create(:favorite, user:, favoritable: gone)
      gone.update!(status: :sold, sold_at: Time.current)

      get "/api/v1/me/favorites", headers: auth_headers(user)

      expect(ids).to eq([ second.id, first.id ])
    end

    it "cannot favorite a listing outside the market" do
      post "/api/v1/listings/#{create(:listing).id}/favorite", headers: auth_headers(user)

      expect(response).to have_http_status(:not_found)
    end

    it "requires a signed-in user" do
      post "/api/v1/listings/#{listing.id}/favorite", headers: guest_headers
      expect(response).to have_http_status(:unauthorized)

      get "/api/v1/me/favorites", headers: guest_headers
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "POST /api/v1/listings/:id/report" do
    let(:listing) { create(:listing, :active) }

    def report(as, reason: "fraud", note: nil)
      post "/api/v1/listings/#{listing.id}/report", params: { reason:, note: }.compact, headers: auth_headers(as)
    end

    it "records the report" do
      report(user, reason: "wrong_info", note: "السعر مش حقيقي")

      expect(response).to have_http_status(:created)
      expect(listing.reports.sole).to have_attributes(reporter: user, reason: "wrong_info", note: "السعر مش حقيقي")
      expect(listing.reload).to be_active
    end

    it "accepts one report per user" do
      report(user)
      report(user, reason: "duplicate")

      expect(response).to have_http_status(:conflict)
      expect(json["error"]).to include("code" => "already_reported", "message" => "إنت بلّغت عن الإعلان ده قبل كده، وهنراجعه.")
      expect(listing.reports.count).to eq(1)
    end

    it "sends the listing back to review on the third report, and flags it" do
      2.times { report(create(:user)) }
      expect(listing.reload).to be_active
      expect(listing.flagged_at).to be_nil

      report(create(:user))

      expect(listing.reload).to be_pending
      expect(listing.flagged_at).to be_present
      expect(Listing.visible).not_to include(listing)
    end

    it "counts only reports made since the listing was last approved" do
      2.times { create(:listing_report, listing:, created_at: 2.days.ago) }
      listing.update!(approved_at: 1.day.ago)

      report(user)

      expect(listing.reload).to be_active
    end

    it "refuses an unknown reason, a missing one, and the owner's own listing" do
      report(user, reason: "boring")
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to have_key("reason")

      post "/api/v1/listings/#{listing.id}/report", headers: auth_headers(user)
      expect(response).to have_http_status(:bad_request)

      report(listing.owner)
      expect(response).to have_http_status(:forbidden)

      expect(listing.reports).to be_empty
    end

    it "cannot report a listing outside the market, or as a guest" do
      post "/api/v1/listings/#{create(:listing).id}/report", params: { reason: "fraud" }, headers: auth_headers(user)
      expect(response).to have_http_status(:not_found)

      post "/api/v1/listings/#{listing.id}/report", params: { reason: "fraud" }, headers: guest_headers
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
