require "rails_helper"

RSpec.describe "Admin review of marketplace listings", type: :request do
  let(:owner) { create(:user) }
  let(:listing) { create(:listing, owner:, title: "موتوسيكل حلاوة", images_count: 2) }

  context "as a reviewer admin" do
    let!(:reviewer) { sign_in_admin(create(:user, :admin, password: "password123")) }

    it "shows pending listings in the review queue and counts them in the sidebar" do
      listing
      get "/admin/reviews"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("موتوسيكل حلاوة", approve_admin_listing_path(listing))
      expect(Nokogiri::HTML(response.body).at_css(".nav-link[href='/admin/reviews'] .nav-count").text).to eq("1")
    end

    it "lists and filters the listings" do
      listing
      live = create(:listing, :active, title: "كنبة")

      get "/admin/listings", params: { status: "pending" }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("موتوسيكل حلاوة")
      expect(response.body).not_to include(live.title)

      get "/admin/listings", params: { q: "كنبه" }
      expect(response.body).to include("كنبة")
    end

    it "shows a listing with its photos, seller and reports" do
      create(:listing_report, listing:, reason: :prohibited, note: "مسروق")

      get "/admin/listings/#{listing.id}"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(owner.phone, "ممنوع بيعه", "مسروق", "الصور مش واضحة")
      expect(Nokogiri::HTML(response.body).css("[data-tab-panel=images] img").size).to eq(2)
    end

    it "approves through the review service and tells the owner" do
      patch "/admin/listings/#{listing.id}/approve"

      expect(listing.reload).to be_active
      expect(listing.reviewed_by).to eq(reviewer)
      expect(Notification.where(user: owner, kind: :listing_approved).count).to eq(1)
    end

    it "rejects with a preset reason, details, or both, and requires one" do
      patch "/admin/listings/#{listing.id}/reject", params: { preset: "", reason: " " }
      expect(listing.reload).to be_pending
      expect(flash[:alert]).to be_present

      patch "/admin/listings/#{listing.id}/reject", params: { preset: "الصور مش واضحة", reason: "الصورة التانية مقلوبة" }
      expect(listing.reload).to be_rejected
      expect(listing.rejection_reason).to eq("الصور مش واضحة — الصورة التانية مقلوبة")
      expect(Notification.where(user: owner, kind: :listing_rejected).count).to eq(1)
    end

    it "removes a listing" do
      delete "/admin/listings/#{listing.id}"

      expect(response).to redirect_to(admin_listings_path)
      expect(Listing.find_by(id: listing.id)).to be_nil
    end
  end

  it "is closed to people who are not reviewers" do
    get "/admin/listings"
    expect(response).to redirect_to(admin_login_path)

    patch "/admin/listings/#{listing.id}/approve"
    expect(listing.reload).to be_pending
  end
end
