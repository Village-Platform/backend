require "rails_helper"

RSpec.describe "App config API", type: :request do
  describe "GET /api/v1/app_config" do
    it "reports the default flags, all off, when no flag row exists (features fail closed)" do
      get "/api/v1/app_config"

      expect(response).to have_http_status(:ok)
      expect(json["data"]["features"]).to eq("food_ordering" => false)
    end

    it "sends where DorfSys is for food ordering, null when unset" do
      get "/api/v1/app_config"
      expect(json["data"]).to include("dorfsys_api_url" => nil)

      previous = Rails.configuration.x.dorfsys_api_url
      Rails.configuration.x.dorfsys_api_url = "https://api.dorfsys.com"
      get "/api/v1/app_config"
      expect(json["data"]["dorfsys_api_url"]).to eq("https://api.dorfsys.com")
    ensure
      Rails.configuration.x.dorfsys_api_url = previous
    end

    it "reflects the flags managed from the dashboard, without authentication" do
      create(:feature_flag, key: "beta_feature", enabled: true)
      create(:feature_flag, key: "reviews", enabled: false)

      get "/api/v1/app_config"

      expect(json["data"]["features"]).to eq("food_ordering" => false, "beta_feature" => true, "reviews" => false)
    end

    it "sends unset settings as null and the default support message" do
      get "/api/v1/app_config"

      expect(json["data"]["support"]).to eq(
        "instapay" => nil, "instapay_link" => nil, "vodafone_cash" => nil,
        "message" => AppSetting::DEFAULT_SUPPORT_MESSAGE
      )
      expect(json["data"]["contact"]).to eq("facebook_url" => nil, "whatsapp" => nil)
      expect(json["data"]["android"]).to eq("min_version_code" => nil)
    end

    it "sends the support accounts, contact links and minimum Android version from the dashboard" do
      AppSetting.update_all_from(
        "support_instapay" => "aghour@instapay", "support_instapay_link" => "https://ipn.eg/S/aghour/instapay/abc",
        "support_vodafone_cash" => "010 1234 5678", "support_message" => "شكرًا ليك",
        "contact_facebook_url" => "https://facebook.com/aghour", "contact_whatsapp" => "+20 1012345678",
        "android_min_version_code" => "57"
      )

      get "/api/v1/app_config"

      expect(json["data"]["support"]).to eq(
        "instapay" => "aghour@instapay", "instapay_link" => "https://ipn.eg/S/aghour/instapay/abc",
        "vodafone_cash" => "01012345678", "message" => "شكرًا ليك"
      )
      expect(json["data"]["contact"]).to eq("facebook_url" => "https://facebook.com/aghour", "whatsapp" => "01012345678")
      expect(json["data"]["android"]).to eq("min_version_code" => 57)
    end

    it "is publicly cacheable for five minutes" do
      get "/api/v1/app_config"

      expect(response.headers["Cache-Control"]).to include("public", "max-age=300")
    end
  end
end
