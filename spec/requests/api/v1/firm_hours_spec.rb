require "rails_helper"

# Structured hours, open-now and the Discover filters on /api/v1/firms.
RSpec.describe "Firm hours and Discover filters", type: :request do
  let(:category) { create(:category) }
  let(:owner) { create(:user, :subscribed) }

  # Saturday 2026-12-05, 13:00 in Cairo.
  before { travel_to(Time.find_zone("Africa/Cairo").local(2026, 12, 5, 13)) }

  def every_day(opens, closes, firm) = FirmHour::DAYS.each { firm.hours.create!(day_of_week: _1, opens_minute: opens, closes_minute: closes) }

  describe "creating and editing" do
    it "accepts per-day hours, a 24h flag and a note, and returns them with the status" do
      post "/api/v1/firms", params: { firm: {
        name: "صيدلية النور", category_id: category.id, working_hours: "من ١٠ إلى ١٠",
        hours: [ { day_of_week: 0, opens_at: "10:00", closes_at: "22:00" }, { day_of_week: 6, is_closed: true } ],
        hours_note: "بالحجز المسبق"
      } }, headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:created)
      data = json["data"]
      expect(data["working_hours"]).to eq("من ١٠ إلى ١٠")
      expect(data["hours"]).to eq([
        { "day_of_week" => 0, "is_closed" => false, "opens_at" => "10:00", "closes_at" => "22:00" },
        { "day_of_week" => 6, "is_closed" => true, "opens_at" => nil, "closes_at" => nil }
      ])
      expect(data).to include("is_open_now" => true, "status_text" => "بالحجز المسبق", "is_24h" => false,
                              "hours_note" => "بالحجز المسبق", "is_featured" => false)
    end

    it "expands same_hours to the whole week, past midnight and with days off" do
      post "/api/v1/firms", params: { firm: {
        name: "كافيه", category_id: category.id,
        same_hours: { opens_at: "15:00", closes_at: "00:00", closed_days: [ 6 ] }
      } }, headers: auth_headers(owner), as: :json

      hours = json.dig("data", "hours")
      expect(hours.size).to eq(7)
      expect(hours.first).to include("opens_at" => "15:00", "closes_at" => "00:00")
      expect(hours.last).to include("day_of_week" => 6, "is_closed" => true)
      expect(json.dig("data", "status_text")).to eq("مقفول · يفتح ٣ العصر")
    end

    it "reads 24h firms as always open" do
      post "/api/v1/firms", params: { firm: { name: "صيدلية", category_id: category.id, is_24h: true } },
                            headers: auth_headers(owner), as: :json

      expect(json["data"]).to include("is_24h" => true, "is_open_now" => true, "status_text" => "مفتوح ٢٤ ساعة")
    end

    it "answers null for a firm without structured hours" do
      post "/api/v1/firms", params: { firm: { name: "ورشة", category_id: category.id } }, headers: auth_headers(owner), as: :json

      expect(json["data"]).to include("is_open_now" => nil, "status_text" => nil, "hours" => [])
    end

    it "rejects a malformed time in Arabic and saves nothing" do
      post "/api/v1/firms", params: { firm: {
        name: "ورشة", category_id: category.id, hours: [ { day_of_week: 0, opens_at: "25:00", closes_at: "10:00" } ]
      } }, headers: auth_headers(owner), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details", "hours")).to eq([ I18n.t("errors.api.invalid_hours") ])
      expect(Firm.count).to eq(0)
    end

    it "accepts Arabic digits" do
      post "/api/v1/firms", params: { firm: {
        name: "ورشة", category_id: category.id, same_hours: { opens_at: "٠٩:٠٠", closes_at: "١٧:٣٠" }
      } }, headers: auth_headers(owner), as: :json

      expect(json.dig("data", "hours", 0)).to include("opens_at" => "09:00", "closes_at" => "17:30")
    end

    it "replaces hours on edit and leaves them alone when none are sent" do
      firm = create(:firm, owner:, category:)
      every_day(600, 1320, firm)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { phone: "01099999999" } }, headers: auth_headers(owner), as: :json
      expect(firm.hours.count).to eq(7)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { hours: [ { day_of_week: 2, opens_at: "09:00", closes_at: "13:00" } ] } },
                                        headers: auth_headers(owner), as: :json
      expect(firm.reload.hours.map(&:day_of_week)).to eq([ 2 ])

      patch "/api/v1/firms/#{firm.id}", params: { firm: { hours: [] } }, headers: auth_headers(owner), as: :json
      expect(firm.reload.hours).to be_empty
    end

    it "sends an approved firm back to review when an owner who cannot publish changes only its hours" do
      firm = create(:firm, owner:, category:)
      owner.subscriptions.update_all(ends_at: 1.minute.ago)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { same_hours: { opens_at: "09:00", closes_at: "17:00" } } },
                                        headers: auth_headers(owner), as: :json

      expect(json.dig("data", "status")).to eq("pending")
    end

    it "lets only moderators feature a firm" do
      firm = create(:firm, owner:, category:)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { is_featured: true } }, headers: auth_headers(owner), as: :json
      expect(firm.reload.featured).to be(false)

      patch "/api/v1/firms/#{firm.id}", params: { firm: { is_featured: true } }, headers: auth_headers(create(:user, :super_admin)), as: :json
      expect(firm.reload.featured).to be(true)
    end
  end

  describe "listing filters" do
    it "filters open_now in Cairo time, including ranges past midnight and 24h firms" do
      every_day(600, 1320, create(:firm, name: "نهاري", category:))
      every_day(1080, 120, create(:firm, name: "ليلي", category:))
      create(:firm, name: "طول اليوم", category:, open_24h: true)
      create(:firm, name: "مش معروف", category:)

      get "/api/v1/firms", params: { open_now: true }
      expect(json["data"].map { _1["name"] }).to contain_exactly("نهاري", "طول اليوم")

      # 01:00 Sunday: the night shift that started Saturday is still open.
      travel_to(Time.find_zone("Africa/Cairo").local(2026, 12, 6, 1))
      get "/api/v1/firms", params: { open_now: "true" }
      expect(json["data"].map { _1["name"] }).to contain_exactly("ليلي", "طول اليوم")
    end

    it "searches Arabic names ignoring hamza, ta marbuta and diacritics" do
      create(:firm, name: "صيدليّة الأمل", category:)
      create(:firm, name: "مكتبة إقرأ", category:)

      get "/api/v1/firms", params: { q: "صيدلية الامل" }
      expect(json["data"].map { _1["name"] }).to eq([ "صيدليّة الأمل" ])

      get "/api/v1/firms", params: { q: "مكتبه اقرا" }
      expect(json["data"].map { _1["name"] }).to eq([ "مكتبة إقرأ" ])
    end

    it "combines filters with category_id" do
      other = create(:category)
      every_day(600, 1320, create(:firm, name: "هنا", category:))
      every_day(600, 1320, create(:firm, name: "هناك", category: other))

      get "/api/v1/firms", params: { open_now: true, category_id: category.id }
      expect(json["data"].map { _1["name"] }).to eq([ "هنا" ])
    end

    it "filters by a bounding box and returns each firm's coordinates" do
      create(:firm, name: "جوه", category:, latitude: 30.30, longitude: 31.14)
      create(:firm, name: "بره", category:, latitude: 30.50, longitude: 31.14)
      create(:firm, name: "من غير مكان", category:)

      get "/api/v1/firms", params: { min_lat: 30.2, max_lat: 30.4, min_lng: 31.0, max_lng: 31.2 }

      expect(json["data"].map { _1["name"] }).to eq([ "جوه" ])
      expect(json.dig("data", 0)).to include("latitude" => 30.3, "longitude" => 31.14)
    end

    it "needs all four bounds" do
      get "/api/v1/firms", params: { min_lat: 30.2, max_lat: 30.4 }

      expect(response).to have_http_status(:bad_request)
    end

    it "filters featured firms" do
      create(:firm, name: "مميز", category:, featured: true)
      create(:firm, name: "عادي", category:)

      get "/api/v1/firms", params: { featured: true }
      expect(json["data"].map { _1["name"] }).to eq([ "مميز" ])
    end
  end
end
