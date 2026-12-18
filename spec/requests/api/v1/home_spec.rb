require "rails_helper"

RSpec.describe "Home API", type: :request do
  let(:user) { create(:user, name: "خالد العبادي") }

  before { travel_to(Time.find_zone("Africa/Cairo").local(2026, 12, 5, 13)) }

  describe "GET /api/v1/home" do
    it "returns every section in one call" do
      create(:category, name: "صيدليات", position: 2)
      create(:category, name: "دكاترة", position: 1)
      create(:category, name: "مخفي", active: false)
      create(:article, title: "قديم", kind: :news, published_at: 3.days.ago)
      create(:article, title: "إعلان", kind: :announcement, published_at: 2.days.ago)
      create(:article, title: "وفاة", kind: :deaths, published_at: 1.day.ago)
      create(:article, title: "أحدث خبر", kind: :news, body: "تفاصيل الخبر", published_at: 1.hour.ago)
      create(:article, :pending, title: "مستني", published_at: 1.minute.ago)
      7.times { |i| create(:listing, :active, title: "إعلان #{i}", created_at: (i + 1).hours.ago) }
      create(:listing, :active, :free, title: "هدية", created_at: 1.minute.ago)
      create(:listing, title: "قيد المراجعة")
      featured = create(:firm, name: "صيدلية مميزة", featured: true)
      FirmHour::DAYS.each { featured.hours.create!(day_of_week: _1, opens_minute: 600, closes_minute: 1440 - 60) }
      create(:firm, name: "عادي")
      create(:firm, :pending, name: "مميز مستني", featured: true)
      EmergencyNumber.create!(name: "الإسعاف", number: "123", position: 1, show_on_home: true, icon: "ambulance")
      EmergencyNumber.create!(name: "شرطة النجدة", number: "122", position: 2, show_on_home: true, icon: "police", home_label: "النجدة")
      # In the directory (GET /emergency_numbers) only, not a Home shortcut.
      EmergencyNumber.create!(name: "طوارئ الغاز", number: "129", position: 3)
      user.notifications.create!(kind: :system_announcement, title: "T", body: "B")
      user.notifications.create!(kind: :system_announcement, title: "T", body: "B", read_at: Time.current)

      get "/api/v1/home", headers: auth_headers(user)

      expect(response).to have_http_status(:ok)
      data = json["data"]
      expect(data["user"]).to include("id" => user.id, "first_name" => "خالد", "avatar_initial" => "خ",
                                      "avatar_url" => nil, "unread_notifications_count" => 1)
      names = data["categories"].map { _1["name"] }
      expect(names & [ "دكاترة", "صيدليات", "مخفي" ]).to eq([ "دكاترة", "صيدليات" ])
      expect(data["categories"].first.keys).to include("icon", "icon_url")

      news = data["latest_news"]
      expect(news["featured"]).to include("title" => "أحدث خبر", "body" => "تفاصيل الخبر", "type_label" => "خبر")
      expect(news["items"].map { [ _1["title"], _1["type_label"] ] }).to eq([ [ "وفاة", "وفاة" ], [ "إعلان", "إعلان" ] ])
      expect(news["items"].first["author"].keys).to contain_exactly("id", "name", "verified", "avatar_url")
      expect(news["items"].first).to include("excerpt", "comments_count" => 0)

      market = data["new_in_market"]
      expect(market.size).to eq(6)
      expect(market.first).to include("title" => "هدية", "price_text" => "ببلاش")
      expect(market.second).to include("title" => "إعلان 0", "price_text" => "١٬٥٠٠ ج")
      expect(market.first["cover_thumb_url"]).to start_with("/rails/active_storage/")

      expect(data["featured_businesses"].map { _1["name"] }).to eq([ "صيدلية مميزة" ])
      expect(data["featured_businesses"].first).to include("is_open_now" => true, "status_text" => "مفتوح · يقفل ١١ بالليل")

      expect(data["emergency_numbers"]).to eq([
        { "id" => EmergencyNumber.first.id, "name" => "الإسعاف", "number" => "123", "icon" => "ambulance", "home_label" => "الإسعاف" },
        { "id" => EmergencyNumber.second.id, "name" => "شرطة النجدة", "number" => "122", "icon" => "police", "home_label" => "النجدة" }
      ])
    end

    it "keeps a name's prefix with the first name" do
      get "/api/v1/home", headers: auth_headers(create(:user, name: "أم أحمد السيد"))

      expect(json.dig("data", "user")).to include("first_name" => "أم أحمد", "avatar_initial" => "أ")
    end

    it "answers a guest with user null" do
      post "/api/v1/auth/guest"
      token = json.dig("data", "token")

      get "/api/v1/home", headers: { "Authorization" => "Bearer #{token}" }

      expect(response).to have_http_status(:ok)
      expect(json["data"]["user"]).to be_nil
      expect(json["data"]["latest_news"]).to eq("featured" => nil, "items" => [])
    end

    it "caches the shared sections for a minute and keeps the user part fresh" do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      EmergencyNumber.create!(name: "الإسعاف", number: "123", show_on_home: true)

      get "/api/v1/home", headers: auth_headers(user)
      EmergencyNumber.create!(name: "المطافي", number: "180", show_on_home: true)
      user.notifications.create!(kind: :system_announcement, title: "T", body: "B")
      get "/api/v1/home", headers: auth_headers(user)

      expect(json["data"]["emergency_numbers"].size).to eq(1)
      expect(json.dig("data", "user", "unread_notifications_count")).to eq(1)

      travel 61.seconds
      get "/api/v1/home", headers: auth_headers(user)
      expect(json["data"]["emergency_numbers"].size).to eq(2)
    end

    it "runs a fixed number of queries however much there is to show" do
      count_queries = lambda do
        queries = 0
        callback = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get "/api/v1/home", headers: auth_headers(user) }
        queries
      end

      seed = lambda do
        create(:category)
        create(:article, published_at: 1.hour.ago).attachments.attach(io: file_fixture("receipt.png").open, filename: "a.png")
        create(:listing, :active, images_count: 2)
        create(:firm, featured: true).hours.create!(day_of_week: 0, opens_minute: 600, closes_minute: 1200)
        EmergencyNumber.create!(name: "رقم", number: rand(1000..9999).to_s)
      end

      # The first request after new photos also records their variants; measure the one after.
      seed.call
      count_queries.call
      few = count_queries.call
      3.times { seed.call }
      count_queries.call
      expect(count_queries.call).to eq(few)
    end
  end

  describe "GET /api/v1/me/summary" do
    it "counts the user's own firms, articles and listings by state" do
      create(:firm, owner: user)
      create(:firm, :pending, owner: user)
      create(:firm, owner: user, status: :suspended, rejection_reason: "ناقص صور")
      create(:firm, owner: user, status: :suspended)
      create(:firm)
      create(:article, author: user)
      create_list(:article, 2, :pending, author: user)
      create(:article, :rejected, author: user)
      create(:listing, owner: user)
      create(:listing, :active, owner: user)
      create(:listing, :sold, owner: user)
      create(:listing, :rejected, owner: user)

      get "/api/v1/me/summary", headers: auth_headers(user)

      expect(json["data"]).to eq(
        "businesses" => { "pending" => 1, "published" => 1, "rejected" => 1, "suspended" => 1, "total" => 4 },
        "news" => { "pending" => 2, "published" => 1, "rejected" => 1, "total" => 4 },
        "listings" => { "pending" => 1, "published" => 1, "rejected" => 1, "sold" => 1, "expired" => 0, "rented" => 0, "total" => 4 }
      )
    end

    it "counts what an ordinary user just submitted through the create endpoints as pending" do
      post "/api/v1/firms", params: { firm: { name: "ورشة", category_id: create(:category).id } }, headers: auth_headers(user), as: :json
      expect(json.dig("data", "status")).to eq("pending")
      %w[ news announcement article ].each do |kind|
        post "/api/v1/articles", params: { article: { title: "عنوان #{kind}", body: "نص", kind: } }, headers: auth_headers(user), as: :json
        expect(json.dig("data")).to include("kind" => kind, "review_status" => "pending")
      end
      post "/api/v1/listings", headers: auth_headers(user), params: {
        listing: { title: "عجلة", category_id: create(:listing_category).id, condition: "used", price_type: "free" },
        images: [ fixture_file_upload("receipt.png", "image/png") ]
      }
      expect(json.dig("data", "status")).to eq("pending")

      get "/api/v1/me/summary", headers: auth_headers(user)

      expect(json["data"].transform_values { _1["pending"] }).to eq("businesses" => 1, "news" => 3, "listings" => 1)
    end

    it "needs a signed-in user" do
      get "/api/v1/me/summary"

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
