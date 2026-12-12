require "rails_helper"

RSpec.describe "Marketplace review API", type: :request do
  let(:owner) { create(:user) }
  let(:reviewer) { create(:user, :admin) }
  let(:listing) { create(:listing, owner:, title: "تلاجة توشيبا") }

  describe "GET /api/v1/admin/listings" do
    it "lists pending listings oldest first, with photos, seller and reports" do
      newer = create(:listing, created_at: 1.hour.ago)
      older = create(:listing, owner:, created_at: 2.days.ago, images_count: 2)
      create(:listing, :active)
      create(:listing_report, listing: older, reason: :fraud, note: "طلب تحويل قبل المعاينة")

      get "/api/v1/admin/listings", headers: auth_headers(reviewer)

      expect(response).to have_http_status(:ok)
      expect(json["data"].map { _1["id"] }).to eq([ older.id, newer.id ])
      first = json["data"].first
      expect(first["images"].size).to eq(2)
      expect(first["owner"]).to eq("id" => owner.id, "name" => owner.name, "phone" => owner.phone)
      expect(first["reports_count"]).to eq(1)
      expect(first["reports"].sole).to include("reason" => "fraud", "label" => "احتيال", "note" => "طلب تحويل قبل المعاينة")
      expect(json.dig("meta", "rejection_reasons")).to eq(Listings::Review::PRESET_REASONS)
    end

    it "filters by another status" do
      active = create(:listing, :active)

      get "/api/v1/admin/listings", params: { status: "active" }, headers: auth_headers(reviewer)

      expect(json["data"].map { _1["id"] }).to eq([ active.id ])
    end
  end

  describe "PATCH /api/v1/admin/listings/:id/approve" do
    it "publishes the listing for 30 days and tells the owner once" do
      travel_to(Time.zone.local(2026, 12, 4, 10)) do
        listing.update_columns(flagged_at: 1.hour.ago)
        patch "/api/v1/admin/listings/#{listing.id}/approve", headers: auth_headers(reviewer)

        expect(response).to have_http_status(:ok)
        listing.reload
        expect(listing).to have_attributes(status: "active", approved_at: Time.current, expires_at: 30.days.from_now,
                                           reviewed_by: reviewer, flagged_at: nil)
        expect(Listing.visible).to include(listing)
      end

      notification = Notification.where(user: owner).sole
      expect(notification).to have_attributes(kind: "listing_approved", title: "إعلانك اتنشر",
                                              body: "إعلانك «تلاجة توشيبا» اتنشر في سوق أجهور ✅")
      expect(notification.data).to include("screen" => "my_listing", "id" => listing.id.to_s,
                                           "listing_id" => listing.id, "type" => "listing_status")
    end

    it "approves a rejected listing too, but not one already live" do
      rejected = create(:listing, :rejected)
      patch "/api/v1/admin/listings/#{rejected.id}/approve", headers: auth_headers(reviewer)
      expect(rejected.reload).to be_active

      patch "/api/v1/admin/listings/#{rejected.id}/approve", headers: auth_headers(reviewer)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "code")).to eq("already_reviewed")
      expect(Notification.where(kind: :listing_approved).count).to eq(1)
    end
  end

  describe "PATCH /api/v1/admin/listings/:id/reject" do
    it "rejects with a reason the owner sees, and tells them once" do
      patch "/api/v1/admin/listings/#{listing.id}/reject", params: { reason: "الصور مش واضحة" }, headers: auth_headers(reviewer)

      expect(response).to have_http_status(:ok)
      expect(json["data"]).to include("status" => "rejected", "rejection_reason" => "الصور مش واضحة")
      notification = Notification.where(user: owner).sole
      expect(notification).to have_attributes(kind: "listing_rejected", body: "إعلانك «تلاجة توشيبا» محتاج تعديل: الصور مش واضحة")
      expect(notification.data).to include("screen" => "my_listing", "listing_id" => listing.id)
    end

    it "takes an active listing out of the market" do
      live = create(:listing, :active)
      patch "/api/v1/admin/listings/#{live.id}/reject", params: { reason: "ممنوع بيعه" }, headers: auth_headers(reviewer)

      expect(live.reload).to be_rejected
      expect(Listing.visible).not_to include(live)
    end

    it "requires a reason" do
      patch "/api/v1/admin/listings/#{listing.id}/reject", params: { reason: " " }, headers: auth_headers(reviewer)

      expect(response).to have_http_status(:bad_request)
      expect(listing.reload).to be_pending
      expect(Notification.count).to eq(0)
    end

    it "refuses a sold listing" do
      sold = create(:listing, :sold)
      patch "/api/v1/admin/listings/#{sold.id}/reject", params: { reason: "مكرر" }, headers: auth_headers(reviewer)

      expect(response).to have_http_status(:unprocessable_content)
      expect(sold.reload).to be_sold
    end
  end

  describe "DELETE /api/v1/admin/listings/:id" do
    it "removes the listing" do
      live = create(:listing, :active)
      delete "/api/v1/admin/listings/#{live.id}", headers: auth_headers(reviewer)

      expect(response).to have_http_status(:no_content)
      expect(Listing.find_by(id: live.id)).to be_nil
    end
  end

  describe "access" do
    it "is for admins and super admins only" do
      super_admin = create(:user, :super_admin)
      patch "/api/v1/admin/listings/#{listing.id}/approve", headers: auth_headers(super_admin)
      expect(response).to have_http_status(:ok)

      other = create(:listing)
      [ create(:user), create(:user, :subscribed), other.owner ].each do |user|
        get "/api/v1/admin/listings", headers: auth_headers(user)
        expect(response).to have_http_status(:forbidden)
        patch "/api/v1/admin/listings/#{other.id}/approve", headers: auth_headers(user)
        expect(response).to have_http_status(:forbidden)
        patch "/api/v1/admin/listings/#{other.id}/reject", params: { reason: "x" }, headers: auth_headers(user)
        expect(response).to have_http_status(:forbidden)
        delete "/api/v1/admin/listings/#{other.id}", headers: auth_headers(user)
        expect(response).to have_http_status(:forbidden)
      end
      expect(other.reload).to be_pending

      get "/api/v1/admin/listings"
      expect(response).to have_http_status(:unauthorized)
    end
  end

  it "does not notify other users about a new listing" do
    create(:user)
    post "/api/v1/listings", headers: auth_headers(owner), params: {
      listing: { title: "عجلة", category_id: create(:listing_category).id, condition: "used", price_type: "free" },
      images: [ fixture_file_upload("receipt.png", "image/png") ]
    }

    expect(response).to have_http_status(:created)
    expect(Notification.count).to eq(0)
  end
end
