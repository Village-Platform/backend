require "rails_helper"

RSpec.describe "Emergency numbers API", type: :request do
  let(:headers) { { "Authorization" => "Bearer #{JsonWebToken.encode({ typ: "guest" })}" } }

  def add(name, number, **attributes) = EmergencyNumber.create!(name:, number:, **attributes)

  it "answers the directory by section, each in position order, with the filters in use" do
    police = add("شرطة النجدة", "122", category: "critical", position: 2, tags: %w[immediate], icon: "police",
                                     show_on_home: true, home_label: "النجدة")
    ambulance = add("الإسعاف", "123", category: "critical", position: 1, tags: %w[immediate health], icon: "ambulance")
    gas = add("طوارئ الغاز الطبيعي", "129", category: "utilities", position: 3, tags: %w[utilities], icon: "gas")
    add("القليوبية", "114", category: "local_services", position: 4, alternative_number: "0133222979")

    get "/api/v1/emergency_numbers", headers: headers

    expect(response).to have_http_status(:ok)
    categories = json.dig("data", "categories")
    expect(categories.map { _1["key"] }).to eq(%w[ critical local_services utilities ])
    expect(categories.first["name"]).to eq("الحالات الحرجة والطوارئ")
    expect(categories.first["numbers"].map { _1["id"] }).to eq([ ambulance.id, police.id ])
    expect(categories.first["numbers"].second).to eq(
      "id" => police.id, "name" => "شرطة النجدة", "number" => "122", "alternative_number" => nil,
      "icon" => "police", "tags" => [ "immediate" ], "show_on_home" => true, "home_label" => "النجدة"
    )
    expect(categories.second["numbers"].first).to include("alternative_number" => "0133222979", "home_label" => "القليوبية")
    expect(categories.third["numbers"].map { _1["id"] }).to eq([ gas.id ])
    expect(json.dig("data", "filters")).to eq([
      { "key" => "immediate", "name" => "طوارئ فورية" },
      { "key" => "utilities", "name" => "المرافق" },
      { "key" => "health", "name" => "الصحة" }
    ])
  end

  it "answers an empty directory without sections or filters" do
    get "/api/v1/emergency_numbers", headers: headers

    expect(json["data"]).to eq("categories" => [], "filters" => [])
  end

  it "is cacheable, and answers 304 to a conditional request until a number changes" do
    number = add("الإسعاف", "123")

    get "/api/v1/emergency_numbers", headers: headers
    etag = response.headers["ETag"]
    expect(response.headers["Cache-Control"]).to include("public", "max-age=300")

    get "/api/v1/emergency_numbers", headers: headers.merge("If-None-Match" => etag)
    expect(response).to have_http_status(:not_modified)

    number.update!(name: "الإسعاف 123")
    get "/api/v1/emergency_numbers", headers: headers.merge("If-None-Match" => etag)
    expect(response).to have_http_status(:ok)
  end

  context "when API_TOKEN_REQUIRED is on" do
    around do |example|
      Rails.configuration.x.api_token_required = true
      example.run
    ensure
      Rails.configuration.x.api_token_required = false
    end

    it "needs a token like the rest of the API" do
      get "/api/v1/emergency_numbers"
      expect(response).to have_http_status(:unauthorized)

      get "/api/v1/emergency_numbers", headers: headers
      expect(response).to have_http_status(:ok)
    end
  end
end
