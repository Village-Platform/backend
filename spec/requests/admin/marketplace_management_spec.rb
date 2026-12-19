require "rails_helper"

RSpec.describe "Admin marketplace management", type: :request do
  let(:reviewer) { create(:user, :admin, password: "password123") }

  describe "market settings" do
    it "shows every setting with the YAML's default as the placeholder" do
      sign_in_admin

      get "/admin/market_settings"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("إعلانات السوق", "طلبات الشراء والإيجار", "نبهني",
                                       "settings[market_listing_days]", "settings[market_blocked_words]")
    end

    it "saves them, and the market uses them at once" do
      sign_in_admin
      owner = create(:user)

      patch "/admin/market_settings", params: { settings: {
        market_listing_days: "45", market_max_open_listings: "1", market_blocked_words: "  سلاح \n\nبرشام\nسلاح"
      } }

      expect(response).to redirect_to("/admin/market_settings")
      expect(MarketSettings.listing_days).to eq(45)
      expect(MarketSettings.blocked_words).to eq(%w[ سلاح برشام ])
      expect(MarketSettings.wanted_request_days).to eq(Rails.configuration.x.marketplace.wanted_request_days)

      listing = create(:listing, owner:)
      Listings::Review.approve(listing:, reviewer: create(:user, :super_admin))
      expect(listing.reload.expires_at).to be_within(1.minute).of(45.days.from_now)
      expect { Listings::Limits.check_open!(owner) }.to raise_error(Submissions::LimitError)
    end

    it "goes back to the default when a field is emptied" do
      sign_in_admin
      AppSetting.create!(key: "market_listing_days", value: "45")

      patch "/admin/market_settings", params: { settings: { market_listing_days: "" } }

      expect(MarketSettings.listing_days).to eq(Rails.configuration.x.marketplace.listing_days)
    end

    it "refuses a number out of range and saves nothing" do
      sign_in_admin

      patch "/admin/market_settings", params: { settings: { market_listing_days: "45", market_reports_to_review: "0" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("رقم من ١ إلى ١٠٠")
      expect(AppSetting.count).to eq(0)
    end

    it "keeps them apart from the app settings page" do
      sign_in_admin

      patch "/admin/app_settings", params: { settings: { market_listing_days: "45" } }

      expect(AppSetting.count).to eq(0)
    end

    it "lets an admin read but not change them" do
      sign_in_admin(reviewer)

      get "/admin/market_settings"
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('value="حفظ"')

      patch "/admin/market_settings", params: { settings: { market_listing_days: "45" } }
      expect(AppSetting.count).to eq(0)
    end
  end

  describe "market categories" do
    before { real_estate_category }

    it "lists the categories with the real estate types under their section" do
      sign_in_admin
      create(:listing_category, name: "أثاث")

      get "/admin/listing_categories"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("أثاث", "عقارات وأراضي", "شقة", "أرض زراعية")
    end

    it "adds a category the apps then show" do
      sign_in_admin

      post "/admin/listing_categories", params: { listing_category: { name: "كتب", icon: "other", position: 3, active: "1" } }

      expect(response).to redirect_to("/admin/listing_categories")
      get "/api/v1/listing_categories", headers: auth_headers(create(:user))
      expect(json["data"].map { _1["name"] }).to include("كتب")
    end

    it "renames and hides a real estate type, and the catalog sync keeps the name" do
      sign_in_admin
      flat = real_estate_category("flat")

      patch "/admin/listing_categories/#{flat.id}", params: { listing_category: { name: "شقة سكنية", active: "0", icon: "phones" } }

      expect(flat.reload).to have_attributes(name: "شقة سكنية", active: false, icon: "flat", key: "flat")
      RealEstate::Catalog.sync!
      expect(flat.reload.name).to eq("شقة سكنية")

      get "/api/v1/listing_categories", headers: auth_headers(create(:user))
      types = json["data"].find { _1["key"] == "real_estate" }["sub_types"].map { _1["key"] }
      expect(types).not_to include("flat")
    end

    it "never deletes the code's categories, nor one that has listings" do
      sign_in_admin
      used = create(:listing_category, name: "موبايلات")
      create(:listing, category: used)
      flat = real_estate_category("flat")

      delete "/admin/listing_categories/#{flat.id}"
      expect(flash[:alert]).to include("يعتمد عليه التطبيق")
      delete "/admin/listing_categories/#{used.id}"

      expect(ListingCategory.exists?(flat.id)).to be(true)
      expect(ListingCategory.exists?(used.id)).to be(true)
    end

    it "deletes an empty category" do
      sign_in_admin
      empty = create(:listing_category, name: "تجربة")

      delete "/admin/listing_categories/#{empty.id}"

      expect(ListingCategory.exists?(empty.id)).to be(false)
    end

    it "shows a type's fields" do
      sign_in_admin

      get "/admin/listing_categories/#{real_estate_category("flat").id}"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("الحقول", "المساحة")
    end

    it "lets an admin read but not change them" do
      sign_in_admin(reviewer)
      category = create(:listing_category, name: "أثاث")

      get "/admin/listing_categories"
      expect(response).to have_http_status(:ok)

      patch "/admin/listing_categories/#{category.id}/toggle"
      expect(category.reload.active).to be(true)
    end
  end

  describe "listing actions" do
    before { sign_in_admin }

    it "edits a listing without sending it back to review" do
      listing = create(:listing, :active, title: "تلاجة")
      other = create(:listing_category, name: "أجهزة")

      patch "/admin/listings/#{listing.id}", params: { listing: { title: "تلاجة توشيبا", price: "2000", category_id: other.id } }

      expect(response).to redirect_to("/admin/listings/#{listing.id}")
      expect(listing.reload).to have_attributes(title: "تلاجة توشيبا", price: 2000, category: other, status: "active")
    end

    it "does not move a listing into the real estate section" do
      listing = create(:listing, :active)

      patch "/admin/listings/#{listing.id}", params: { listing: { category_id: real_estate_category("flat").id } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(listing.reload.category).not_to eq(real_estate_category("flat"))
    end

    it "republishes an expired listing, ends an active one and closes one as sold" do
      expired = create(:listing, :expired)
      active = create(:listing, :active)
      selling = create(:listing, :active)

      patch "/admin/listings/#{expired.id}/republish"
      patch "/admin/listings/#{active.id}/expire"
      patch "/admin/listings/#{selling.id}/mark_closed"

      expect(expired.reload).to be_active
      expect(expired.expires_at).to be > 29.days.from_now
      expect(active.reload).to be_expired
      expect(selling.reload).to be_sold
    end

    it "closes a rent listing as rented" do
      listing = create(:listing, :flat, :active)

      patch "/admin/listings/#{listing.id}/mark_closed"

      expect(listing.reload).to be_rented
    end

    it "refuses an action the status does not allow" do
      pending = create(:listing)

      patch "/admin/listings/#{pending.id}/expire"

      expect(flash[:alert]).to include("في حالته الحالية")
      expect(pending.reload).to be_pending
    end

    it "lists deleted listings and restores one" do
      listing = create(:listing, :active, title: "غسالة")
      listing.destroy

      get "/admin/listings", params: { deleted: "1" }
      expect(response.body).to include("غسالة")

      patch "/admin/listings/#{listing.id}/restore"
      expect(Listing.find(listing.id)).to be_active
    end

    it "keeps the actions from admins" do
      listing = create(:listing, :active)
      sign_in_admin(reviewer)

      patch "/admin/listings/#{listing.id}/expire"
      get "/admin/listings/#{listing.id}/edit"

      expect(response).to redirect_to("/admin")
      expect(listing.reload).to be_active
    end
  end

  describe "wanted request actions" do
    before { sign_in_admin }

    it "edits a request without a review" do
      request = create(:wanted_request, :active)

      patch "/admin/wanted_requests/#{request.id}",
            params: { wanted_request: { title: "شقة إيجار دور أول", budget_max: "3000", category_id: real_estate_category("house").id } }

      expect(request.reload).to have_attributes(title: "شقة إيجار دور أول", budget_max: 3000, status: "active")
      expect(request.category.key).to eq("house")
    end

    it "closes an active request and republishes it" do
      request = create(:wanted_request, :active)

      patch "/admin/wanted_requests/#{request.id}/mark_closed"
      expect(request.reload).to be_closed

      patch "/admin/wanted_requests/#{request.id}/republish"
      expect(request.reload).to be_active
      expect(request.closed_at).to be_nil
    end

    it "shows the new name" do
      get "/admin/wanted_requests"

      expect(response.body).to include("طلبات الشراء والإيجار")
    end
  end

  describe "reports" do
    it "lists every report and dismisses one" do
      sign_in_admin
      listing = create(:listing, :active, title: "موبايل مسروق")
      report = create(:listing_report, listing:, reason: :fraud, note: "مش بتاعه")

      get "/admin/listing_reports"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("موبايل مسروق", "احتيال", "مش بتاعه")

      delete "/admin/listing_reports/#{report.id}"
      expect(ListingReport.exists?(report.id)).to be(false)
    end

    it "lets an admin read them but not dismiss them" do
      report = create(:listing_report)
      sign_in_admin(reviewer)

      get "/admin/listing_reports"
      expect(response).to have_http_status(:ok)

      delete "/admin/listing_reports/#{report.id}"
      expect(ListingReport.exists?(report.id)).to be(true)
    end
  end

  describe "saved searches" do
    it "lists the users' alerts" do
      sign_in_admin(reviewer)
      user = create(:user, name: "سامي")
      SavedSearch.create!(user:, category: real_estate_category("flat"), label: "شقة في البلد", filters_input: { deal_type: "rent" })

      get "/admin/saved_searches"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("شقة في البلد", "سامي")
    end
  end

  it "renders every new page and form for a super admin" do
    sign_in_admin
    listing = create(:listing, :flat, :active)
    deleted = create(:listing, :active).tap(&:destroy)
    request = create(:wanted_request, :active)
    category = create(:listing_category)

    pages = [ "/admin/listings/#{listing.id}", "/admin/listings/#{listing.id}/edit", "/admin/listings/#{deleted.id}",
              "/admin/wanted_requests/#{request.id}", "/admin/wanted_requests/#{request.id}/edit",
              "/admin/listing_categories/new", "/admin/listing_categories/#{category.id}/edit",
              "/admin/listing_categories/#{real_estate_category.id}", "/admin/listing_categories/#{real_estate_category("flat").id}/edit" ]
    pages.each do |path|
      get path
      expect(response).to have_http_status(:ok), path
    end

    get "/admin/listings/#{listing.id}"
    expect(response.body).to include("تعديل", "تجديد المدة", "اتأجر", "إنهاء")
    get "/admin/listings/#{deleted.id}"
    expect(response.body).to include("استعادة")
  end

  it "groups the market pages in the menu" do
    sign_in_admin

    get "/admin"

    menu = Nokogiri::HTML(response.body).css("nav .nav-link").map(&:text).map(&:squish)
    expect(menu).to include("إعلانات السوق", "طلبات الشراء والإيجار", "بلاغات السوق", "نبهني", "أقسام السوق", "إعدادات السوق")
  end
end
