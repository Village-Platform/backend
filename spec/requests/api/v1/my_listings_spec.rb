require "rails_helper"

RSpec.describe "Marketplace owner API", type: :request do
  let(:owner) { create(:user) }
  let(:category) { create(:listing_category) }

  def png = fixture_file_upload("receipt.png", "image/png")

  def listing_params(**overrides)
    { title: "تلاجة توشيبا ١٦ قدم", category_id: category.id, condition: "used", price_type: "negotiable",
      price: "4500", description: "شغالة كويس", location_note: "جنب الجامع الكبير" }.merge(overrides)
  end

  describe "POST /api/v1/listings" do
    def create_listing(user = owner, listing: listing_params, images: [ png, png ])
      post "/api/v1/listings", params: { listing:, images: }.compact, headers: user && auth_headers(user)
    end

    it "creates a pending listing with its photos in order" do
      create_listing

      expect(response).to have_http_status(:created)
      data = json["data"]
      expect(data).to include("title" => "تلاجة توشيبا ١٦ قدم", "price" => 4500, "price_type" => "negotiable",
                              "condition" => "used", "status" => "pending", "rejection_reason" => nil,
                              "expires_at" => nil, "days_left" => nil)
      expect(data["category"]).to include("id" => category.id, "name" => category.name)

      listing = Listing.find(data["id"])
      expect(listing.owner).to eq(owner)
      expect(data["images"].map { _1["id"] }).to eq(listing.images.ids)
      expect(data["images"].map { _1["position"] }).to eq([ 0, 1 ])
      expect(listing.images.first.file.content_type).to eq("image/png")
      expect(data["images"].first["url"]).to start_with("/rails/active_storage/representations/proxy/")
      expect(data["cover_thumb_url"]).to eq(data["images"].first["thumb_url"])
      expect(data["cover_thumb_url"]).not_to eq(data["images"].first["url"])
    end

    it "creates a free listing without a price" do
      create_listing(listing: listing_params(price_type: "free", price: ""))

      expect(response).to have_http_status(:created)
      expect(json.dig("data", "price")).to be_nil
    end

    it "starts pending even for reviewers" do
      create_listing(create(:user, :super_admin))

      expect(json.dig("data", "status")).to eq("pending")
    end

    it "returns the errors per field, in Arabic" do
      create_listing(listing: listing_params(title: "ab", price: "", condition: "broken", category_id: ""), images: nil)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "code")).to eq("validation_failed")
      details = json.dig("error", "details")
      expect(details.keys).to include("title", "price", "condition", "category", "images")
      expect(details["images"]).to eq([ "لازم تضيف صورة واحدة على الأقل" ])
      expect(details["title"].first).to include("العنوان")
      expect(Listing.count).to eq(0)
    end

    it "refuses a price on a free item and a missing price on a fixed one" do
      create_listing(listing: listing_params(price_type: "free", price: "100"))
      expect(json.dig("error", "details")).to have_key("price")

      create_listing(listing: listing_params(price_type: "fixed", price: "0"))
      expect(json.dig("error", "details")).to have_key("price")
    end

    it "refuses more than five photos" do
      create_listing(images: Array.new(6) { png })

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details", "images").first).to include("5")
      expect(ListingImage.count).to eq(0)
    end

    it "refuses a file that is not an image, whatever type it claims" do
      create_listing(images: [ png, fixture_file_upload("receipt.txt", "image/jpeg") ])

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details", "images").first).to include("PNG")
      expect(Listing.count).to eq(0)
    end

    it "refuses a photo over 5MB" do
      stub_const("ListingImage::MAX_SIZE", 10)
      create_listing

      expect(json.dig("error", "details", "images").first).to include("5MB")
    end

    it "refuses an inactive category" do
      category.update!(active: false)
      create_listing

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to have_key("category")
    end

    it "answers 400 to a photo list that is not files" do
      create_listing(images: [ "12" ])

      expect(response).to have_http_status(:bad_request)
    end

    it "requires a signed-in user" do
      create_listing(nil)

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "GET /api/v1/me/listings" do
    it "lists only the user's own listings, newest first, with the owner fields" do
      older = create(:listing, :active, owner:, created_at: 2.days.ago, images_count: 1)
      newer = create(:listing, :rejected, owner:)
      create(:listing, :active)

      travel_to(Time.zone.local(2026, 12, 3, 12)) do
        older.update_columns(expires_at: 10.days.from_now)
        get "/api/v1/me/listings", headers: auth_headers(owner)
      end

      expect(response).to have_http_status(:ok)
      expect(json["data"].map { _1["id"] }).to eq([ newer.id, older.id ])
      expect(json["data"].first).to include("status" => "rejected", "rejection_reason" => "الصور مش واضحة", "days_left" => nil)
      expect(json["data"].last).to include("status" => "active", "days_left" => 10)
      expect(json["data"].last["cover_thumb_url"]).to be_present
      expect(json["meta"]).to include("total" => 2)
    end

    it "filters by one status or several" do
      active = create(:listing, :active, owner:)
      expired = create(:listing, :expired, owner:)
      rejected = create(:listing, :rejected, owner:)

      get "/api/v1/me/listings", params: { status: "active" }, headers: auth_headers(owner)
      expect(json["data"].map { _1["id"] }).to eq([ active.id ])

      get "/api/v1/me/listings", params: { status: "expired,rejected" }, headers: auth_headers(owner)
      expect(json["data"].map { _1["id"] }).to contain_exactly(expired.id, rejected.id)

      get "/api/v1/me/listings", params: { status: "deleted" }, headers: auth_headers(owner)
      expect(response).to have_http_status(:bad_request)
    end
  end

  describe "PUT /api/v1/me/listings/:id" do
    def update_listing(listing, user = owner, **params)
      put "/api/v1/me/listings/#{listing.id}", params:, headers: auth_headers(user)
    end

    it "sends an active listing back to review when its title changes" do
      listing = create(:listing, :active, owner:, images_count: 1)
      update_listing(listing, listing: { title: "تلاجة شارب" })

      expect(response).to have_http_status(:ok)
      expect(json.dig("data", "status")).to eq("pending")
      expect(listing.reload).to have_attributes(title: "تلاجة شارب", status: "pending")
      expect(Listing.visible).not_to include(listing)
    end

    it "sends an active listing back to review when its price or price type changes" do
      listing = create(:listing, :active, owner:, images_count: 1)
      update_listing(listing, listing: { price: "1600" })
      expect(json.dig("data", "status")).to eq("pending")

      other = create(:listing, :active, owner:, images_count: 1)
      update_listing(other, listing: { price_type: "free", price: "" })
      expect(json.dig("data", "status")).to eq("pending")
    end

    it "keeps an active listing live for other edits, and for unchanged values" do
      listing = create(:listing, :active, owner:, images_count: 1)
      update_listing(listing, listing: { description: "وصف جديد", condition: "like_new", title: listing.title,
                                         price: listing.price.to_s })

      expect(json.dig("data", "status")).to eq("active")
      expect(listing.reload).to have_attributes(description: "وصف جديد", condition: "like_new")
    end

    it "sends an active listing back to review when a photo is added, but not when one is removed or reordered" do
      listing = create(:listing, :active, owner:, images_count: 3)
      first, second, third = listing.images.to_a

      update_listing(listing, images: [ third.id, first.id ])
      expect(json.dig("data", "status")).to eq("active")
      expect(json.dig("data", "images").map { _1["id"] }).to eq([ third.id, first.id ])
      expect(ListingImage.exists?(second.id)).to be(false)

      update_listing(listing, images: [ first.id.to_s, png ])
      expect(json.dig("data", "status")).to eq("pending")
      expect(json.dig("data", "images").size).to eq(2)
      expect(json.dig("data", "images").first["id"]).to eq(first.id)
    end

    it "refuses to remove every photo, and photo ids of another listing" do
      listing = create(:listing, :active, owner:, images_count: 1)
      foreign = create(:listing, images_count: 1).images.first

      update_listing(listing, images: [ foreign.id ])
      expect(response).to have_http_status(:bad_request)

      put "/api/v1/me/listings/#{listing.id}", params: { images: [] }, headers: auth_headers(owner), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details", "images")).to be_present
      expect(listing.images.count).to eq(1)
    end

    it "resubmits a rejected listing on any edit and clears the reason" do
      listing = create(:listing, :rejected, owner:, images_count: 1)
      update_listing(listing, listing: { description: "وصف أوضح" })

      expect(json["data"]).to include("status" => "pending", "rejection_reason" => nil)
    end

    it "keeps a pending listing pending" do
      listing = create(:listing, owner:, images_count: 1)
      update_listing(listing, listing: { title: "عنوان تاني" })

      expect(json.dig("data", "status")).to eq("pending")
    end

    it "sends an edited expired listing to review instead of leaving it to renew" do
      listing = create(:listing, :expired, owner:, images_count: 1)

      update_listing(listing, listing: { location_note: "قدام المدرسة" })
      expect(json.dig("data", "status")).to eq("expired")

      update_listing(listing, listing: { title: "عنوان جديد" })
      expect(json.dig("data", "status")).to eq("pending")
    end

    it "refuses to edit a sold listing" do
      listing = create(:listing, :sold, owner:, images_count: 1)
      update_listing(listing, listing: { title: "عنوان جديد" })

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to include("code" => "listing_sold", "message" => "الإعلان ده اتباع خلاص، مينفعش يتعدّل")
    end

    it "returns validation errors per field" do
      listing = create(:listing, :active, owner:, images_count: 1)
      update_listing(listing, listing: { title: "a" * 81 })

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to have_key("title")
      expect(listing.reload).to be_active
    end
  end

  describe "POST /api/v1/me/listings/:id/sold" do
    it "closes an active listing as sold" do
      listing = create(:listing, :active, owner:)
      post "/api/v1/me/listings/#{listing.id}/sold", headers: auth_headers(owner)

      expect(response).to have_http_status(:ok)
      expect(json.dig("data", "status")).to eq("sold")
      expect(listing.reload.sold_at).to be_within(1.minute).of(Time.current)
      expect(Listing.visible).not_to include(listing)
    end

    it "refuses a listing that is not active, in Arabic" do
      listing = create(:listing, owner:)
      post "/api/v1/me/listings/#{listing.id}/sold", headers: auth_headers(owner)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to include("code" => "listing_not_active", "message" => "الإعلان ده مش نشط")
      expect(listing.reload).to be_pending
    end
  end

  describe "POST /api/v1/me/listings/:id/renew" do
    it "puts an expired listing back in the market for 30 days" do
      listing = create(:listing, :expired, owner:)

      travel_to(Time.zone.local(2026, 12, 3, 12)) do
        post "/api/v1/me/listings/#{listing.id}/renew", headers: auth_headers(owner)

        expect(response).to have_http_status(:ok)
        expect(json["data"]).to include("status" => "active", "days_left" => 30)
        expect(listing.reload.expires_at).to eq(30.days.from_now)
        expect(Listing.visible).to include(listing)
      end
    end

    it "refuses a listing that is not expired" do
      listing = create(:listing, :active, owner:)
      post "/api/v1/me/listings/#{listing.id}/renew", headers: auth_headers(owner)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "code")).to eq("listing_not_expired")
    end
  end

  describe "DELETE /api/v1/me/listings/:id" do
    it "deletes the listing and its photos" do
      listing = create(:listing, :active, owner:, images_count: 2)
      delete "/api/v1/me/listings/#{listing.id}", headers: auth_headers(owner)

      expect(response).to have_http_status(:no_content)
      expect(Listing.find_by(id: listing.id)).to be_nil
      expect(ListingImage.where(listing_id: listing.id)).to be_empty
    end
  end

  describe "ownership" do
    let(:listing) { create(:listing, :active, images_count: 1) }

    it "hides another user's listing on every owner action" do
      headers = auth_headers(owner)

      put "/api/v1/me/listings/#{listing.id}", params: { listing: { title: "مسروق" } }, headers: headers
      expect(response).to have_http_status(:not_found)
      post "/api/v1/me/listings/#{listing.id}/sold", headers: headers
      expect(response).to have_http_status(:not_found)
      post "/api/v1/me/listings/#{listing.id}/renew", headers: headers
      expect(response).to have_http_status(:not_found)
      delete "/api/v1/me/listings/#{listing.id}", headers: headers
      expect(response).to have_http_status(:not_found)

      expect(listing.reload).to have_attributes(status: "active", title: listing.title, deleted_at: nil)
    end

    it "requires a signed-in user" do
      get "/api/v1/me/listings"
      expect(response).to have_http_status(:unauthorized)

      post "/api/v1/me/listings/#{listing.id}/sold"
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
