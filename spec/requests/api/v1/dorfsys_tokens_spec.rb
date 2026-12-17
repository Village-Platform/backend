require "rails_helper"

RSpec.describe "DorfSys token API", type: :request do
  let(:key) { OpenSSL::PKey::EC.generate("prime256v1") }
  let(:user) { create(:user, name: "Ahmed Ali", phone: "01012345678") }

  around do |example|
    previous = ENV.to_h.slice("DORFSYS_TOKEN_PRIVATE_KEY", "DORFSYS_TOKEN_KEY_ID")
    ENV["DORFSYS_TOKEN_PRIVATE_KEY"] = key.to_pem
    ENV["DORFSYS_TOKEN_KEY_ID"] = "aghour-test"
    with_feature_rules("food_ordering" => { "rules" => [ { "user_ids" => [ user.id ] } ] }) { example.run }
  ensure
    %w[ DORFSYS_TOKEN_PRIVATE_KEY DORFSYS_TOKEN_KEY_ID ].each { |name| ENV[name] = previous[name] }
  end

  before { create(:feature_flag, key: "food_ordering", enabled: true) }

  # What DorfSys does with the token: verify it with our public key alone.
  def verify(token)
    public_key = OpenSSL::PKey::EC.new(key.public_to_pem)
    JWT.decode(token, public_key, true, algorithm: "ES256", iss: "aghour", verify_iss: true,
                                        aud: "dorfsys", verify_aud: true)
  end

  describe "POST /api/v1/dorfsys/token" do
    it "gives a signed-in user a 15-minute token DorfSys can verify with our public key" do
      freeze_time do
        post "/api/v1/dorfsys/token", headers: auth_headers(user)

        expect(response).to have_http_status(:created)
        expect(json.dig("data", "expires_at")).to eq(15.minutes.from_now.iso8601)

        payload, header = verify(json.dig("data", "token"))
        expect(header).to include("alg" => "ES256", "kid" => "aghour-test")
        expect(payload.except("jti")).to eq(
          "iss" => "aghour", "aud" => "dorfsys", "sub" => user.id.to_s, "name" => "Ahmed Ali",
          "phone" => "01012345678", "iat" => Time.current.to_i, "exp" => 15.minutes.from_now.to_i
        )
        expect(payload["jti"]).to be_present
      end
    end

    it "gives a new jti each time" do
      jtis = Array.new(2) do
        post "/api/v1/dorfsys/token", headers: auth_headers(user)
        verify(json.dig("data", "token")).first["jti"]
      end
      expect(jtis.uniq.size).to eq(2)
    end

    it "refuses guests, so only signed-in users can order" do
      guest = { "Authorization" => "Bearer #{JsonWebToken.encode({ typ: 'guest' })}" }

      post "/api/v1/dorfsys/token", headers: guest

      expect(response).to have_http_status(:unauthorized)
      expect(json.dig("error", "code")).to eq("unauthorized")
    end

    it "refuses a request without a token" do
      post "/api/v1/dorfsys/token"

      expect(response).to have_http_status(:unauthorized)
    end

    it "refuses a deleted user's token" do
      headers = auth_headers(user)
      user.update_columns(deleted_at: Time.current)

      post "/api/v1/dorfsys/token", headers: headers

      expect(response).to have_http_status(:unauthorized)
    end

    it "refuses a user outside the food_ordering rollout, so a patched app can't order either" do
      post "/api/v1/dorfsys/token", headers: auth_headers(create(:user))

      expect(response).to have_http_status(:forbidden)
      expect(json.dig("error", "code")).to eq("feature_unavailable")
    end

    it "refuses everyone while the dashboard switch is off" do
      FeatureFlag.find_by!(key: "food_ordering").update!(enabled: false)

      post "/api/v1/dorfsys/token", headers: auth_headers(user)

      expect(response).to have_http_status(:forbidden)
    end

    it "answers 503 ordering_unavailable without a signing key" do
      ENV["DORFSYS_TOKEN_PRIVATE_KEY"] = nil

      post "/api/v1/dorfsys/token", headers: auth_headers(user)

      expect(response).to have_http_status(:service_unavailable)
      expect(json.dig("error", "code")).to eq("ordering_unavailable")
    end

    it "reads a key written on one line with \\n, as a .env file holds it" do
      ENV["DORFSYS_TOKEN_PRIVATE_KEY"] = key.to_pem.gsub("\n", "\\n")

      post "/api/v1/dorfsys/token", headers: auth_headers(user)

      expect(response).to have_http_status(:created)
      expect { verify(json.dig("data", "token")) }.not_to raise_error
    end
  end
end
