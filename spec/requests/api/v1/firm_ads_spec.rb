require "rails_helper"

RSpec.describe "Firm ads API", type: :request do
  def guest_headers
    { "Authorization" => "Bearer #{JsonWebToken.encode({ typ: "guest" })}" }
  end

  def attach_image(record, filename)
    record.attachments.attach(io: file_fixture("receipt.png").open, filename:, content_type: "image/png")
  end

  it "lists active placements in position order with public firm and category fields" do
    later = create(:firm_advertisement, position: 2)
    first = create(:firm_advertisement, position: 1)
    create(:firm_advertisement, position: 0, active: false)
    hidden_firm_ad = create(:firm_advertisement, firm: create(:firm, :pending), position: 0)

    get "/api/v1/firm_ads"

    expect(response).to have_http_status(:ok)
    expect(json["data"].map { _1["id"] }).to eq([ first.id, later.id ])
    entry = json["data"].first
    firm = first.firm
    expect(entry).to include("id" => first.id, "position" => 1)
    expect(entry.dig("firm", "id")).to eq(firm.id)
    expect(entry.dig("firm", "name")).to eq(firm.name)
    expect(entry.dig("firm", "description")).to eq(firm.description)
    expect(entry.dig("firm", "category")).to include(
      "id" => firm.category.id,
      "name" => firm.category.name,
      "icon" => firm.category.icon
    )
    expect(entry.dig("firm")).not_to have_key("owner_id")
    expect(entry.dig("firm")).not_to have_key("rejection_reason")
    expect(FirmAdvertisement.for_visible_firms).not_to include(hidden_firm_ad)
    expect(json["meta"]).to include("page" => 1, "total" => 2)
  end

  it "includes public URLs for firm and category images" do
    advertisement = create(:firm_advertisement)
    attach_image(advertisement.firm, "firm.png")
    advertisement.firm.category.icon_image.attach(
      io: file_fixture("receipt.png").open, filename: "category.png", content_type: "image/png"
    )

    get "/api/v1/firm_ads"

    entry = json.dig("data", 0, "firm")
    firm_image_url = entry.dig("attachments", 0, "url")
    category_icon_url = entry.dig("category", "icon_url")
    expect(firm_image_url).to start_with("/rails/active_storage/blobs/proxy/")
    expect(category_icon_url).to start_with("/api/v1/categories/#{advertisement.firm.category_id}/icon?v=")

    get firm_image_url
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/png")

    get category_icon_url
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/png")
  end

  it "returns an empty collection when there are no eligible advertisements" do
    create(:firm_advertisement, firm: create(:firm, :pending))
    create(:firm_advertisement, active: false)

    get "/api/v1/firm_ads"

    expect(response).to have_http_status(:ok)
    expect(json).to eq(
      "data" => [],
      "meta" => { "page" => 1, "per_page" => 12, "total" => 0, "total_pages" => 0 }
    )
  end

  context "when API_TOKEN_REQUIRED is on" do
    around do |example|
      previous = Rails.configuration.x.api_token_required
      Rails.configuration.x.api_token_required = true
      example.run
    ensure
      Rails.configuration.x.api_token_required = previous
    end

    it "requires a user or guest token without bypassing the shared API token gate" do
      get "/api/v1/firm_ads"
      expect(response).to have_http_status(:unauthorized)

      get "/api/v1/firm_ads", headers: guest_headers
      expect(response).to have_http_status(:ok)
    end
  end
end
