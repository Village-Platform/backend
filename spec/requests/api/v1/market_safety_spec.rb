require "rails_helper"

RSpec.describe "Marketplace limits and safety", type: :request do
  let(:owner) { create(:user) }
  let(:category) { create(:listing_category) }

  def png = fixture_file_upload("receipt.png", "image/png")

  def create_listing(title: "كنبة أنتريه", description: nil, images: [ png ])
    post "/api/v1/listings", headers: auth_headers(owner), params: {
      listing: { title:, description:, category_id: category.id, condition: "used", price_type: "fixed", price: "900" }.compact,
      images:
    }
  end

  describe "at most 5 listings pending or active" do
    it "refuses a sixth, with the Arabic message as a 403" do
      create_list(:listing, 3, :active, owner:)
      create_list(:listing, 2, owner:)
      create(:listing, :sold, owner:)
      create(:listing, :expired, owner:)
      create(:listing, :rejected, owner:)

      create_listing

      expect(response).to have_http_status(:forbidden)
      expect(json["error"]).to include("code" => "listing_limit_reached",
                                       "message" => "وصلت للحد الأقصى ٥ إعلانات. بيع أو امسح إعلان الأول.")
      expect(owner.listings.count).to eq(8)
    end

    it "frees a place when one is sold or deleted" do
      listings = create_list(:listing, 5, :active, owner:)
      post "/api/v1/me/listings/#{listings.first.id}/sold", headers: auth_headers(owner)

      create_listing

      expect(response).to have_http_status(:created)
    end

    it "applies to renewing and to resubmitting a rejected listing" do
      expired = create(:listing, :expired, owner:)
      rejected = create(:listing, :rejected, owner:)
      create_list(:listing, 5, :active, owner:)

      post "/api/v1/me/listings/#{expired.id}/renew", headers: auth_headers(owner)
      expect(response).to have_http_status(:forbidden)
      expect(expired.reload).to be_expired

      put "/api/v1/me/listings/#{rejected.id}", params: { listing: { title: "عنوان أوضح" } }, headers: auth_headers(owner)
      expect(response).to have_http_status(:forbidden)
      expect(rejected.reload).to have_attributes(status: "rejected", title: rejected.title)
    end

    it "still lets an open listing be edited back to review" do
      listing = create(:listing, :active, owner:)
      create_list(:listing, 4, owner:)

      put "/api/v1/me/listings/#{listing.id}", params: { listing: { title: "عنوان جديد" } }, headers: auth_headers(owner)

      expect(response).to have_http_status(:ok)
      expect(listing.reload).to be_pending
    end

    it "follows the number set on the dashboard" do
      AppSetting.create!(key: "market_max_open_listings", value: "2")
      create_list(:listing, 2, owner:)

      create_listing

      expect(json.dig("error", "message")).to eq("وصلت للحد الأقصى ٢ إعلانات. بيع أو امسح إعلان الأول.")
    end
  end

  describe "at most 10 new listings a day" do
    it "counts deleted listings, and allows more the next day" do
      travel_to(Time.zone.local(2026, 12, 4, 10)) do
        create_list(:listing, 10, :sold, owner:, created_at: 2.hours.ago).first(3).each(&:destroy)

        create_listing
        expect(response).to have_http_status(:forbidden)
        expect(json["error"]).to include("code" => "listing_daily_limit",
                                         "message" => "وصلت للحد الأقصى ١٠ إعلانات جديدة في اليوم. جرّب تاني بكرة.")
      end

      travel_to(Time.zone.local(2026, 12, 5, 9)) do
        create_listing
        expect(response).to have_http_status(:created)
      end
    end
  end

  describe "blocked words" do
    it "flags a new listing for review without rejecting it" do
      create_listing(title: "طبنجه للبيع")

      expect(response).to have_http_status(:created)
      listing = Listing.find(json.dig("data", "id"))
      expect(listing).to be_pending
      expect(listing.flagged_at).to be_present
      expect(listing.flag_reason).to eq("كلمات ممنوعة: طبنجة")
    end

    it "sends an active listing back to review when an edit adds one" do
      listing = create(:listing, :active, owner:)

      put "/api/v1/me/listings/#{listing.id}", params: { listing: { description: "معاه أدويه برد" } }, headers: auth_headers(owner)

      expect(json.dig("data", "status")).to eq("pending")
      expect(listing.reload.flag_reason).to eq("كلمات ممنوعة: أدوية")
      expect(Listing.visible).not_to include(listing)
    end

    it "leaves ordinary listings alone, and the reviewer's decision clears the flag" do
      create_listing(title: "دولاب خشب زان")
      listing = Listing.find(json.dig("data", "id"))
      expect(listing.flagged_at).to be_nil

      listing.update_columns(flagged_at: Time.current, flag_reason: "كلمات ممنوعة: سلاح")
      Listings::Review.approve(listing:, reviewer: create(:user, :admin))
      expect(listing.reload).to have_attributes(status: "active", flagged_at: nil, flag_reason: nil)
    end
  end

  describe "photos" do
    it "stores uploads without their GPS location" do
      jpeg = Rack::Test::UploadedFile.new(StringIO.new(gps_jpeg), "image/jpeg", true, original_filename: "photo.jpg")

      create_listing(images: [ jpeg ])

      expect(response).to have_http_status(:created)
      stored = Listing.find(json.dig("data", "id")).images.first.file
      expect(stored.content_type).to eq("image/jpeg")
      expect(stored.download).not_to include(gps_latitude)
    end

    def gps_latitude = [ 30, 1, 17, 1, 5432, 100 ].pack("V6").b

    def gps_jpeg
      ifd0 = [ 1 ].pack("v") + [ 0x8825, 4, 1, 26 ].pack("vvVV") + [ 0 ].pack("V")
      gps = [ 1 ].pack("v") + [ 0x0002, 5, 3, 44 ].pack("vvVV") + [ 0 ].pack("V")
      payload = "Exif\0\0".b + "II".b + [ 42, 8 ].pack("vV") + ifd0 + gps + gps_latitude
      app1 = "\xFF\xE1".b + [ payload.bytesize + 2 ].pack("n") + payload
      original = file_fixture("photo.jpg").binread
      original.byteslice(0, 2) + app1 + original.byteslice(2..)
    end
  end

  describe "rate limits" do
    let(:store) { ActiveSupport::Cache::MemoryStore.new }

    before { allow(Rails.cache).to receive(:increment) { |*args, **opts| store.increment(*args, **opts) } }

    it "limits favorites and reports to 30 a minute per user" do
      listing = create(:listing, :active)

      30.times { post "/api/v1/listings/#{listing.id}/favorite", headers: auth_headers(owner) }
      expect(response).to have_http_status(:ok)
      post "/api/v1/listings/#{listing.id}/favorite", headers: auth_headers(owner)
      expect(response).to have_http_status(:too_many_requests)
      expect(json.dig("error", "code")).to eq("rate_limited")

      31.times { post "/api/v1/listings/#{listing.id}/report", params: { reason: "fraud" }, headers: auth_headers(owner) }
      expect(response).to have_http_status(:too_many_requests)

      post "/api/v1/listings/#{listing.id}/favorite", headers: auth_headers(create(:user))
      expect(response).to have_http_status(:ok)
    end
  end

  describe "queries" do
    def queries_for
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name].in?([ "SCHEMA", "TRANSACTION" ]) || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { yield }
      count
    end

    def listing_with_extras(**attributes)
      create(:listing, :active, images_count: 2, **attributes).tap do |listing|
        create(:favorite, user: owner, favoritable: listing)
        create(:listing_report, listing:)
      end
    end

    it "do not grow with the number of listings on the list endpoints" do
      reviewer = create(:user, :admin)
      paths = {
        "/api/v1/listings" => auth_headers(owner),
        "/api/v1/me/favorites" => auth_headers(owner),
        "/api/v1/me/listings" => auth_headers(owner),
        "/api/v1/admin/listings?status=active" => auth_headers(reviewer)
      }
      listing_with_extras(owner:)

      few = paths.to_h { |path, headers| [ path, queries_for { get path, headers: } ] }
      3.times { listing_with_extras(owner:) }
      many = paths.to_h { |path, headers| [ path, queries_for { get path, headers: } ] }

      expect(many).to eq(few)
    end
  end
end
