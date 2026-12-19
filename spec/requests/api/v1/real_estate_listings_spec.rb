require "rails_helper"

# عقارات وأراضي: real estate listings are marketplace listings with a sub-type, a deal and attributes.
RSpec.describe "Real estate listings", type: :request do
  let(:owner) { create(:user) }
  let(:reviewer) { create(:user, :super_admin) }

  def png = fixture_file_upload("receipt.png", "image/png")

  def flat_params(**overrides)
    { category_id: real_estate_category("flat").id, title: "شقة للإيجار في شارع المدرسة", price: 2500, price_type: "fixed",
      deal_type: "rent", advertiser_type: "owner", price_unit: "per_month", location_area: "شارع المدرسة",
      attributes: { area_m2: "120", rooms: "3", furnishing: "furnished", floor: "2", meters: %w[ electricity water ],
                    deposit: "5000", papers_status: "registered" } }.deep_merge(overrides)
  end

  def create_listing(listing, images: [ png ], user: owner)
    post "/api/v1/listings", params: { listing:, images: }, headers: auth_headers(user)
  end

  describe "the categories and the form" do
    it "lists real estate as one category with its sub-types" do
      real_estate_category
      get "/api/v1/listing_categories", headers: auth_headers(owner)

      section = json["data"].find { _1["key"] == "real_estate" }
      expect(section).to include("name" => "عقارات وأراضي", "max_images" => 10, "parent_id" => nil)
      expect(section["sub_types"].map { _1["key"] }).to eq(%w[ flat house farm_land building_plot shop ])
      expect(json["data"].map { _1["key"] }).not_to include("flat") # sub-types are not top-level
    end

    it "describes a sub-type's form: its fields, deals and price units" do
      get "/api/v1/listing_categories/#{real_estate_category('farm_land').id}/attributes", headers: auth_headers(owner)

      data = json["data"]
      expect(data["attributes"].map { _1["key"] }).to eq(%w[ papers_status area_sahm irrigation access current_crop soil available_from ])
      expect(data["attributes"].find { _1["key"] == "irrigation" }).to include(
        "type" => "enum", "label" => "الري", "required" => true,
        "options" => [ { "value" => "canal", "label" => "ترعة" }, { "value" => "pump", "label" => "طلمبة" },
                       { "value" => "artesian", "label" => "ارتوازي" } ]
      )
      expect(data["attributes"].find { _1["key"] == "area_sahm" }).to include("type" => "number", "unit" => "سهم", "integer" => true)
      expect(data["price_units"]["sale"]).to eq([ { "value" => "total", "label" => "إجمالي" }, { "value" => "per_qirat", "label" => "القيراط" } ])
      expect(data).to include("real_estate" => true, "listing_days" => 60)
    end

    it "marks the flat's deposit as rent only" do
      get "/api/v1/listing_categories/#{real_estate_category('flat').id}/attributes", headers: auth_headers(owner)

      expect(json.dig("data", "attributes").find { _1["key"] == "deposit" }).to include("deal_type" => "rent", "unit" => "ج")
    end
  end

  describe "creating" do
    it "saves the deal, the attributes and what is worked out from them, pending review" do
      create_listing(flat_params)

      expect(response).to have_http_status(:created)
      expect(json["data"]).to include(
        "status" => "pending", "sub_type" => "flat", "deal_type" => "rent", "rent_period" => "monthly",
        "advertiser_type" => "owner", "price_unit" => "per_month", "location_area" => "شارع المدرسة",
        "total_price" => 2500, "price_text" => "٢٬٥٠٠ ج شهرياً", "is_inspected" => false, "condition" => nil,
        "area_display" => [ "١٢٠ م²" ], "facts" => [ "٣ أوض", "١٢٠ م²", "الدور التاني", "مفروشة", "ورق مسجل" ]
      )
      expect(json.dig("data", "attributes")).to eq(
        "area_m2" => 120, "rooms" => 3, "furnishing" => "furnished", "floor" => 2, "meters" => %w[ electricity water ],
        "deposit" => 5000, "papers_status" => "registered"
      )
    end

    it "answers each bad field with its own Arabic error" do
      create_listing(flat_params(attributes: { rooms: "0", furnishing: "palace", floor: "2.5", area_m2: "", garden: "yes" }))

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to include(
        "attributes.rooms" => [ "عدد الأوض لازم يكون رقم صحيح من ١ لـ ٢٠" ],
        "attributes.furnishing" => [ "التشطيب: اختار من الاختيارات المتاحة" ],
        "attributes.floor" => [ "الدور لازم يكون رقم صحيح من ٠ لـ ٥٠" ],
        "attributes.area_m2" => [ "لازم تحدد المساحة" ],
        "attributes.garden" => [ "الحقل ده مش موجود في القسم ده" ]
      )
      expect(Listing.count).to eq(0)
    end

    it "refuses a rent-only field on a sale and a price unit the deal does not take" do
      create_listing(flat_params(deal_type: "sale", price_unit: "per_qirat", price: 900_000))

      expect(json.dig("error", "details")).to include(
        "attributes.deposit" => [ "التأمين للإيجار بس" ],
        "price_unit" => [ "اختار السعر بـ: إجمالي، المتر" ]
      )
    end

    it "needs the deal, the advertiser and a price" do
      create_listing(flat_params(deal_type: "", advertiser_type: "", price_type: "free", price: ""))

      expect(json.dig("error", "details")).to include(
        "deal_type" => [ "لازم تحدد نوع العرض" ], "advertiser_type" => [ "لازم تحدد المعلن" ],
        "price" => [ "العقار لازم يكون له سعر" ]
      )
    end

    it "asks for a sub-type when the listing is put in عقارات وأراضي itself" do
      create_listing(flat_params(category_id: real_estate_category.id))

      expect(json.dig("error", "details", "category")).to eq([ "اختار نوع العقار (شقة، بيت، أرض…)" ])
    end

    it "keeps real estate fields out of the other categories" do
      create_listing({ category_id: create(:listing_category).id, title: "موبايل", price: 900, price_type: "fixed",
                       condition: "used", deal_type: "sale", attributes: { rooms: "3" } })

      expect(json.dig("error", "details")).to include(
        "deal_type" => [ "مش متاح في القسم ده" ], "attributes.rooms" => [ "الحقل ده مش موجود في القسم ده" ]
      )
    end

    it "takes up to 10 photos for real estate and 5 elsewhere" do
      create_listing(flat_params, images: Array.new(10) { png })
      expect(response).to have_http_status(:created)

      create_listing(flat_params, images: Array.new(11) { png })
      expect(json.dig("error", "details", "images")).to eq([ "لا يمكن أن تزيد عن 10 صور" ])

      create_listing({ category_id: create(:listing_category).id, title: "كنبة", price: 900, price_type: "fixed", condition: "used" },
                     images: Array.new(6) { png })
      expect(json.dig("error", "details", "images")).to eq([ "لا يمكن أن تزيد عن 5 صور" ])
    end

    it "stores farm land in سهم and prices it per قيراط" do
      create_listing({ category_id: real_estate_category("farm_land").id, title: "أرض زراعية على الطريق", price: 300_000,
                       price_type: "fixed", deal_type: "sale", advertiser_type: "broker", price_unit: "per_qirat",
                       location_area: "حوض الشيخ", attributes: { area_sahm: "288", irrigation: "canal", papers_status: "possession" } })

      expect(json["data"]).to include(
        "total_price" => 3_600_000, "price_text" => "٣٠٠٬٠٠٠ ج للقيراط · إجمالي ٣٫٦ مليون",
        "area_display" => [ "١٢ قيراط", "٠٫٥ فدان", "٢٨٨ سهم", "≈ ٢٬١٠٠ م²" ]
      )
      expect(Listing.last.area_m2).to eq(BigDecimal("2100.36"))
    end
  end

  describe "editing" do
    let(:listing) { create(:listing, :flat, :active, owner:) }

    it "merges new attribute values and sends a changed live listing back to review" do
      put "/api/v1/me/listings/#{listing.id}", params: { listing: { attributes: { rooms: "4", furnishing: "" } } },
                                                headers: auth_headers(owner)

      expect(response).to have_http_status(:unprocessable_content) # furnishing is required for a flat
      expect(json.dig("error", "details", "attributes.furnishing")).to eq([ "لازم تحدد التشطيب" ])

      put "/api/v1/me/listings/#{listing.id}", params: { listing: { attributes: { rooms: "4" } } }, headers: auth_headers(owner)

      expect(json["data"]).to include("status" => "pending")
      expect(json.dig("data", "attributes")).to include("rooms" => 4, "area_m2" => 120, "furnishing" => "furnished")
    end

    it "keeps a live listing live when only the area name changes" do
      put "/api/v1/me/listings/#{listing.id}", params: { listing: { location_area: "حوض البحر" } }, headers: auth_headers(owner)

      expect(json["data"]).to include("status" => "active", "location_area" => "حوض البحر")
    end
  end

  describe "rented" do
    let(:listing) { create(:listing, :flat, :active, owner:, expires_at: 10.days.from_now) }

    it "closes a rent listing as rented, and puts it back on the market without review" do
      post "/api/v1/me/listings/#{listing.id}/rented", headers: auth_headers(owner)
      expect(json["data"]).to include("status" => "rented")
      expect(json.dig("data", "rented_at")).to be_present

      get "/api/v1/listings", headers: auth_headers(create(:user))
      expect(json["data"]).to be_empty

      travel_to(1.day.from_now) do
        post "/api/v1/me/listings/#{listing.id}/available", headers: auth_headers(owner)

        expect(json["data"]).to include("status" => "active", "rented_at" => nil)
        expect(listing.reload.expires_at).to be_within(1.minute).of(60.days.from_now)
      end
    end

    it "sends a rented listing to review when the price changes, and keeps it rented otherwise" do
      listing.update!(status: :rented, rented_at: Time.current)

      put "/api/v1/me/listings/#{listing.id}", params: { listing: { description: "شقة نضيفة" } }, headers: auth_headers(owner)
      expect(json.dig("data", "status")).to eq("rented")

      put "/api/v1/me/listings/#{listing.id}", params: { listing: { price: 3000 } }, headers: auth_headers(owner)
      expect(json.dig("data", "status")).to eq("pending")
    end

    it "refuses rented for a sale and sold for a rent, and available unless rented" do
      sale = create(:listing, :farm_land, :active, owner:)

      post "/api/v1/me/listings/#{sale.id}/rented", headers: auth_headers(owner)
      expect(json.dig("error", "code")).to eq("listing_not_for_rent")

      post "/api/v1/me/listings/#{listing.id}/sold", headers: auth_headers(owner)
      expect(json.dig("error", "code")).to eq("listing_for_rent")

      post "/api/v1/me/listings/#{listing.id}/available", headers: auth_headers(owner)
      expect(json.dig("error", "code")).to eq("listing_not_rented")
    end
  end

  describe "60 days in the market" do
    it "approves real estate for 60 days and other listings for 30" do
      flat = create(:listing, :flat, owner:)
      phone = create(:listing, owner:)

      Listings::Review.approve(listing: flat, reviewer:)
      Listings::Review.approve(listing: phone, reviewer:)

      expect(flat.reload.expires_at).to be_within(1.minute).of(60.days.from_now)
      expect(phone.reload.expires_at).to be_within(1.minute).of(30.days.from_now)
    end

    it "renews an expired real estate listing for 60 days" do
      flat = create(:listing, :flat, owner:, status: :expired, approved_at: 61.days.ago, expires_at: 1.day.ago)

      post "/api/v1/me/listings/#{flat.id}/renew", headers: auth_headers(owner)

      expect(flat.reload.expires_at).to be_within(1.minute).of(60.days.from_now)
    end

    it "expires it with the daily job once the 60 days are over" do
      flat = create(:listing, :flat, owner:)
      Listings::Review.approve(listing: flat, reviewer:)

      travel_to(59.days.from_now) { ListingExpiryJob.perform_now }
      expect(flat.reload).to be_active

      travel_to(61.days.from_now) { ListingExpiryJob.perform_now }
      expect(flat.reload).to be_expired
    end
  end

  describe "filters" do
    let(:viewer) { create(:user) }
    let!(:flat) { create(:listing, :flat, :active, title: "شقة ٣ أوض", price: 2500) }
    let!(:big_flat) do
      create(:listing, :flat, :active, title: "شقة كبيرة", price: 4000, advertiser_type: :broker, is_inspected: true,
                                       specs: { "papers_status" => "registered", "area_m2" => 200, "rooms" => 5, "furnishing" => "empty" })
    end
    let!(:farm) { create(:listing, :farm_land, :active, title: "أرض زراعية ١٢ قيراط") } # 3.6 million
    let!(:small_farm) do
      create(:listing, :farm_land, :active, title: "أرض زراعية صغيرة", price: 250_000,
                                            specs: { "papers_status" => "possession", "area_sahm" => 96, "irrigation" => "pump" })
    end
    let!(:plot) { create(:listing, :building_plot, :active, title: "أرض مباني داخل الكردون") }
    let!(:phone) { create(:listing, :active, title: "موبايل") }

    def titles(**filters)
      get "/api/v1/listings", params: filters, headers: auth_headers(viewer)
      expect(response).to have_http_status(:ok)
      json["data"].map { _1["title"] }
    end

    it "shows the whole section under its parent, one sub-type, or several" do
      section = real_estate_category.id
      expect(titles(category_id: section)).to match_array([ flat, big_flat, farm, small_farm, plot ].map(&:title))
      expect(titles(category_id: real_estate_category("farm_land").id)).to match_array([ farm, small_farm ].map(&:title))
      expect(titles(category_id: section, sub_type: "flat,building_plot")).to match_array([ flat, big_flat, plot ].map(&:title))
    end

    it "filters by deal, advertiser, inspection and the attributes" do
      expect(titles(deal_type: "rent")).to match_array([ flat, big_flat ].map(&:title))
      expect(titles(advertiser_type: "broker")).to eq([ big_flat.title ])
      expect(titles(is_inspected: "true")).to eq([ big_flat.title ])
      expect(titles(rooms: "3,4")).to eq([ flat.title ])
      expect(titles(furnishing: "empty")).to eq([ big_flat.title ])
      expect(titles(inside_kordon: "yes")).to eq([ plot.title ])
      expect(titles(irrigation: "pump")).to eq([ small_farm.title ])
    end

    it "filters the whole price and the area, in m² or قيراط" do
      expect(titles(category_id: real_estate_category.id, min_price: 1_000_001)).to match_array([ farm, plot ].map(&:title))
      expect(titles(category_id: real_estate_category("farm_land").id, max_price: 1_000_000)).to eq([ small_farm.title ]) # 4 قيراط × 250,000
      expect(titles(min_area: 150, max_area: 250)).to match_array([ big_flat, plot ].map(&:title))
      expect(titles(area_unit: "qirat", min_area: 10)).to eq([ farm.title ])
      expect(titles(area_unit: "qirat", max_area: 5)).to match_array([ flat, big_flat, small_farm, plot ].map(&:title))
    end

    it "sorts by the whole price" do
      expect(titles(category_id: real_estate_category.id, sort: "price_desc").first).to eq(farm.title)
      expect(titles(category_id: real_estate_category.id, sort: "price_asc").first).to eq(flat.title)
    end

    it "answers 400 for a value it does not know" do
      %i[ deal_type furnishing inside_kordon irrigation sub_type area_unit rooms ].each do |key|
        get "/api/v1/listings", params: { key => "nonsense" }, headers: auth_headers(viewer)
        expect(response).to have_http_status(:bad_request), key.to_s
      end
    end
  end

  describe "details" do
    it "lists the attributes with Arabic labels and values" do
      flat = create(:listing, :flat, :active, specs: { "papers_status" => "registered", "area_m2" => 120, "rooms" => 3,
                                                       "furnishing" => "furnished", "meters" => %w[ electricity gas ] })

      get "/api/v1/listings/#{flat.id}", headers: auth_headers(owner)

      expect(json.dig("data", "attribute_rows")).to eq([
        { "key" => "papers_status", "label" => "الورق", "value" => "registered", "text" => "مسجل" },
        { "key" => "area_m2", "label" => "المساحة", "value" => 120, "text" => "١٢٠ م²" },
        { "key" => "rooms", "label" => "عدد الأوض", "value" => 3, "text" => "٣" },
        { "key" => "furnishing", "label" => "التشطيب", "value" => "furnished", "text" => "مفروشة" },
        { "key" => "meters", "label" => "العدادات", "value" => %w[ electricity gas ], "text" => "كهرباء، غاز" }
      ])
    end
  end

  describe "admin" do
    let(:flat) { create(:listing, :flat) }

    it "marks a listing inspected and back, from the API" do
      patch "/api/v1/admin/listings/#{flat.id}/inspection", params: { is_inspected: true }, headers: auth_headers(reviewer), as: :json
      expect(json.dig("data", "is_inspected")).to be(true)

      patch "/api/v1/admin/listings/#{flat.id}/inspection", params: { is_inspected: false }, headers: auth_headers(reviewer), as: :json
      expect(json.dig("data", "is_inspected")).to be(false)

      patch "/api/v1/admin/listings/#{flat.id}/inspection", params: { is_inspected: true }, headers: auth_headers(owner), as: :json
      expect(response).to have_http_status(:forbidden)
    end

    it "keeps is_inspected out of the owner's hands" do
      put "/api/v1/me/listings/#{flat.id}", params: { listing: { is_inspected: true } }, headers: auth_headers(flat.owner)

      expect(flat.reload.is_inspected).to be(false)
    end

    it "shows the attributes in the review queue, with the new reject reasons" do
      flat
      get "/api/v1/admin/listings", headers: auth_headers(reviewer)

      expect(json.dig("data", 0, "attribute_rows").map { _1["key"] }).to include("rooms", "furnishing")
      expect(json.dig("meta", "rejection_reasons")).to include("معلومات المساحة أو السعر غير منطقية", "إعلان وهمي")
    end

    it "takes the new report reasons" do
      listing = create(:listing, :flat, :active)

      post "/api/v1/listings/#{listing.id}/report", params: { reason: "already_closed" }, headers: auth_headers(owner), as: :json
      expect(response).to have_http_status(:created)
      post "/api/v1/listings/#{listing.id}/report", params: { reason: "fake" }, headers: auth_headers(create(:user)), as: :json
      expect(response).to have_http_status(:created)
      expect(listing.reports.pluck(:reason)).to contain_exactly("already_closed", "fake")
    end
  end

  describe "older apps" do
    let(:old_app) { auth_headers(owner).merge("X-App-Version" => "10.0.3", "X-Platform" => "android") }
    let(:new_app) { auth_headers(owner).merge("X-App-Version" => "10.1.0", "X-Platform" => "android") }
    let!(:flat) { create(:listing, :flat, :active) }
    let!(:phone) { create(:listing, :active) }

    around do |example|
      config = Rails.configuration.x.marketplace
      config.real_estate_min_app_version = "10.1.0"
      example.run
    ensure
      config.real_estate_min_app_version = ""
    end

    it "leaves real estate out of their market, categories and home feed" do
      get "/api/v1/listings", headers: old_app
      expect(json["data"].map { _1["id"] }).to eq([ phone.id ])

      get "/api/v1/listing_categories", headers: old_app
      expect(json["data"].map { _1["key"] }).not_to include("real_estate")

      get "/api/v1/home", headers: old_app
      expect(json.dig("data", "new_in_market").map { _1["id"] }).to eq([ phone.id ])
    end

    it "shows it to the PWA, on any device" do
      %w[web ios].each do |platform|
        get "/api/v1/listings", headers: auth_headers(owner).merge("X-App-Version" => "1.0.0", "X-Platform" => platform)
        expect(json["data"].map { _1["id"] }).to contain_exactly(flat.id, phone.id)

        get "/api/v1/listing_categories", headers: auth_headers(owner).merge("X-Platform" => platform)
        expect(json["data"].map { _1["key"] }).to include("real_estate")
      end
    end

    it "leaves it out for a client that names no platform" do
      get "/api/v1/listings", headers: auth_headers(owner)
      expect(json["data"].map { _1["id"] }).to eq([ phone.id ])
    end

    it "shows it to apps that read the price unit" do
      get "/api/v1/listings", headers: new_app
      expect(json["data"].map { _1["id"] }).to contain_exactly(flat.id, phone.id)

      get "/api/v1/listing_categories", headers: new_app
      expect(json["data"].map { _1["key"] }).to include("real_estate")

      get "/api/v1/home", headers: new_app
      market = json.dig("data", "new_in_market")
      expect(market.map { _1["id"] }).to contain_exactly(flat.id, phone.id)
      expect(market.find { _1["id"] == flat.id }).to include("deal_type" => "rent", "price_text" => flat.price_text)
      expect(market.find { _1["id"] == phone.id }["deal_type"]).to be_nil
    end
  end

  describe "listings the previous release saved during the rollout" do
    it "filters and sorts them by price, though total_price is missing or stale" do
      missing = create(:listing, :active, price: 5000)
      stale = create(:listing, :active, price: 800)
      missing.update_columns(total_price: nil)
      stale.update_columns(total_price: 9000)

      get "/api/v1/listings", params: { min_price: 1000, sort: "price_desc" }, headers: auth_headers(owner)
      expect(json["data"].map { _1["id"] }).to eq([ missing.id ])

      get "/api/v1/listings", params: { sort: "price_desc" }, headers: auth_headers(owner)
      expect(json["data"].map { _1["id"] }).to eq([ missing.id, stale.id ])
      expect(json["data"].map { _1["total_price"] }).to eq([ 5000, 800 ])
    end
  end

  describe "the catalog" do
    it "adopts a category made in the dashboard under a sub-type's name" do
      existing = create(:listing_category, name: "شقة")

      expect { RealEstate::Catalog.sync! }.not_to raise_error
      expect(existing.reload).to have_attributes(key: "flat", parent: ListingCategory.find_by!(key: "real_estate"))
    end
  end
end
