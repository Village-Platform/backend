require "rails_helper"

RSpec.describe "Observability metrics", :metrics, type: :request do
  describe "HTTP requests" do
    it "records duration by route, method, status and surface" do
      get "/api/v1/categories"

      expect(metric_value("http.server.request.duration",
                          "http.route" => "Api::V1::CategoriesController#index",
                          "http.request.method" => "GET",
                          "http.response.status_code" => 200,
                          "app.surface" => "api")).to eq(1)
    end

    it "leaves the health check out" do
      get "/up"

      expect(metric_value("http.server.request.duration")).to eq(0)
    end

    it "counts API clients by platform and major.minor app version" do
      get "/api/v1/categories", headers: { "X-App-Platform" => "Android", "X-App-Version" => "1.4.2 (build 87)" }
      get "/api/v1/categories"
      get "/api/v1/categories", headers: { "X-App-Platform" => "<script>", "X-App-Version" => "latest" }

      expect(metric_value("aghour.api.client_requests", "client.platform" => "android", "client.app_version" => "1.4")).to eq(1)
      expect(metric_value("aghour.api.client_requests", "client.platform" => "unknown", "client.app_version" => "unknown")).to eq(2)
    end
  end

  it "counts error responses by code and status" do
    get "/api/v1/firms/0"

    expect(metric_value("aghour.api.errors", code: "not_found", status: 404)).to eq(1)
  end

  describe "auth" do
    let!(:user) { create(:user, phone: "01099999999", password: "password123") }

    it "counts API logins by result" do
      post "/api/v1/auth/login", params: { phone: "01099999999", password: "password123" }, as: :json
      post "/api/v1/auth/login", params: { phone: "01099999999", password: "wrong" }, as: :json

      expect(metric_value("aghour.auth.logins", surface: "api", result: "success")).to eq(1)
      expect(metric_value("aghour.auth.logins", surface: "api", result: "invalid_credentials")).to eq(1)
    end

    it "counts dashboard logins, including rejected non-admins" do
      sign_in_admin
      post "/admin/login", params: { phone: user.phone, password: "password123" }

      expect(metric_value("aghour.auth.logins", surface: "admin", result: "success")).to eq(1)
      expect(metric_value("aghour.auth.logins", surface: "admin", result: "invalid_credentials")).to eq(1)
    end

    it "counts registrations" do
      post "/api/v1/auth/register", params: {
        user: { name: "Owner", phone: "01055555555", password: "password123", password_confirmation: "password123" }
      }, as: :json

      expect(response).to have_http_status(:created)
      expect(metric_value("aghour.auth.registrations")).to eq(1)
    end
  end

  describe "business gauges" do
    it "reports the visible firms" do
      create(:firm)
      create(:firm, :pending)

      Observability::Gauges.reset!

      expect(metric_value("aghour.firms.visible")).to eq(1)
    end
  end
end
