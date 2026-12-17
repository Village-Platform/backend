require "rails_helper"

RSpec.describe "App config API", type: :request do
  describe "GET /api/v1/app_config" do
    it "reports the default flags, all off, when no flag row exists (features fail closed)" do
      get "/api/v1/app_config"

      expect(response).to have_http_status(:ok)
      expect(json["data"]["features"]).to eq("food_browsing" => false, "food_ordering" => false)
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

      expect(json["data"]["features"]).to eq("food_browsing" => false, "food_ordering" => false, "beta_feature" => true, "reviews" => false)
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

    it "is cached for five minutes on the phone only, since the flags depend on the caller" do
      get "/api/v1/app_config"

      expect(response.headers["Cache-Control"]).to include("private", "max-age=300")
      expect(response.headers["Cache-Control"]).not_to include("public")
      expect(response.headers["Vary"]).to include("Authorization", "X-App-Version", "X-Platform", "X-Installation-Id")
    end

    describe "features worked out for the caller (config/feature_flags.yml)" do
      let(:tester) { create(:user) }

      around do |example|
        with_feature_rules("food_ordering" => { "rules" => [ { "user_ids" => [ tester.id ] } ] }) { example.run }
      end

      before { create(:feature_flag, key: "food_ordering", enabled: true) }

      it "turns food ordering on for a listed user only, from the token the app already sends" do
        get "/api/v1/app_config", headers: auth_headers(tester)
        expect(json["data"]["features"]).to include("food_ordering" => true)

        get "/api/v1/app_config", headers: auth_headers(create(:user))
        expect(json["data"]["features"]).to include("food_ordering" => false)

        get "/api/v1/app_config", headers: { "Authorization" => "Bearer #{JsonWebToken.encode({ typ: 'guest' })}" }
        expect(json["data"]["features"]).to include("food_ordering" => false)
      end

      it "shows the restaurants to everyone, guests included, while ordering stays with the testers" do
        create(:feature_flag, key: "food_browsing", enabled: true)

        with_feature_rules("food_browsing" => { "rules" => [ { "everyone" => true } ] },
                           "food_ordering" => { "rules" => [ { "user_ids" => [ tester.id ] } ] }) do
          get "/api/v1/app_config", headers: auth_headers(create(:user))
          expect(json["data"]["features"]).to include("food_browsing" => true, "food_ordering" => false)

          get "/api/v1/app_config", headers: { "Authorization" => "Bearer #{JsonWebToken.encode({ typ: 'guest' })}" }
          expect(json["data"]["features"]).to include("food_browsing" => true, "food_ordering" => false)

          get "/api/v1/app_config", headers: auth_headers(tester)
          expect(json["data"]["features"]).to include("food_browsing" => true, "food_ordering" => true)
        end
      end

      it "keeps it off for everyone when the dashboard switch is off" do
        FeatureFlag.find_by!(key: "food_ordering").update!(enabled: false)

        get "/api/v1/app_config", headers: auth_headers(tester)

        expect(json["data"]["features"]).to include("food_ordering" => false)
      end
    end
  end
end
