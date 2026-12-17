require "rails_helper"

RSpec.describe "Home banners API", type: :request do
  def guest_headers
    { "Authorization" => "Bearer #{JsonWebToken.encode({ typ: "guest" })}" }
  end

  it "lists active banners in position order with the expected fields and image URL" do
    later = create(:home_banner, title: "Later", position: 2, description: nil, destination: nil)
    first = create(:home_banner, title: "First", position: 1, description: "Details", destination: "category:3")
    create(:home_banner, active: false, title: "Hidden", position: 0)

    get "/api/v1/home_banners"

    expect(response).to have_http_status(:ok)
    expect(json["data"].map { _1["id"] }).to eq([ first.id, later.id ])
    expect(json["data"].first).to include(
      "id" => first.id,
      "title" => "First",
      "description" => "Details",
      "destination" => "category:3",
      "position" => 1
    )
    expect(json["data"].first["image_url"]).to start_with("/rails/active_storage/blobs/proxy/")
    expect(json["data"].last).to include("description" => nil, "destination" => nil)
    expect(json["meta"]).to include("page" => 1, "total" => 2)
  end

  it "serves the banner image URL without an API token" do
    create(:home_banner)
    get "/api/v1/home_banners"
    image_url = json.dig("data", 0, "image_url")

    expect(image_url).to be_present
    get image_url

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/png")
    expect(response.body.bytesize).to eq(file_fixture("receipt.png").size)
  end

  it "adds a video URL only to banners with a video, keeping the image as its poster" do
    plain = create(:home_banner, position: 1)
    with_video = create(:home_banner, position: 2)
    with_video.video.attach(io: file_fixture("banner.mp4").open, filename: "banner.mp4", content_type: "video/mp4")

    get "/api/v1/home_banners"

    plain_json, video_json = json["data"]
    expect(plain_json).to include("id" => plain.id, "video_url" => nil)
    expect(video_json["id"]).to eq(with_video.id)
    expect(video_json["image_url"]).to start_with("/rails/active_storage/blobs/proxy/")
    expect(video_json["video_url"]).to start_with("/rails/active_storage/blobs/proxy/")
  end

  it "serves the video without a token, in byte ranges as video players ask" do
    banner = create(:home_banner)
    banner.video.attach(io: file_fixture("banner.mp4").open, filename: "banner.mp4", content_type: "video/mp4")
    get "/api/v1/home_banners"
    video_url = json.dig("data", 0, "video_url")

    get video_url, headers: { "Range" => "bytes=0-99" }

    expect(response).to have_http_status(:partial_content)
    expect(response.media_type).to eq("video/mp4")
    expect(response.body.bytesize).to eq(100)
  end

  it "returns the standard empty collection envelope" do
    get "/api/v1/home_banners"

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
      get "/api/v1/home_banners"
      expect(response).to have_http_status(:unauthorized)

      get "/api/v1/home_banners", headers: guest_headers
      expect(response).to have_http_status(:ok)
    end
  end
end
