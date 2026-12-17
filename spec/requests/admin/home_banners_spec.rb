require "rails_helper"

RSpec.describe "Admin home banners", type: :request do
  let!(:super_admin) { sign_in_admin }

  def banner_params(**attributes)
    { title: "بانر جديد", image: fixture_file_upload("receipt.png", "image/png") }.merge(attributes)
  end

  it "lists banners by position and newest id first for ties" do
    later = create(:home_banner, position: 2)
    first = create(:home_banner, position: 1)
    second = create(:home_banner, position: 1)

    get "/admin/home_banners"

    expect(response).to have_http_status(:ok)
    expect(response.body.index(second.title)).to be < response.body.index(first.title)
    expect(response.body.index(first.title)).to be < response.body.index(later.title)
  end

  it "creates a banner with an image and reports validation errors" do
    expect {
      post "/admin/home_banners", params: { home_banner: banner_params }
    }.to change(HomeBanner, :count).by(1)
    expect(response).to redirect_to("/admin/home_banners")
    expect(HomeBanner.last.image).to be_attached

    post "/admin/home_banners", params: { home_banner: banner_params(title: "", image: fixture_file_upload("receipt.txt", "text/plain")) }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("تعذّر الحفظ")
  end

  it "rejects banner creation without an image" do
    expect {
      post "/admin/home_banners", params: { home_banner: { title: "بدون صورة" } }
    }.not_to change(HomeBanner, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("تعذّر الحفظ")
    expect(response.body).to include("صورة الإعلان")
  end

  it "previews and replaces the current banner image while updating attributes" do
    banner = create(:home_banner, title: "قديم")
    old_blob_id = banner.image.blob.id

    get "/admin/home_banners/#{banner.id}/edit"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("banner-preview")

    patch "/admin/home_banners/#{banner.id}", params: {
      home_banner: banner_params(title: "محدث", description: "وصف", destination: "category:3", position: 4, active: "0")
    }

    expect(response).to redirect_to("/admin/home_banners")
    expect(banner.reload).to have_attributes(title: "محدث", description: "وصف", destination: "category:3", position: 4, active: false)
    expect(banner.image.blob.id).not_to eq(old_blob_id)
  end

  it "preserves the existing image when an update fails validation" do
    banner = create(:home_banner, title: "قديم")
    old_blob_id = banner.image.blob.id

    patch "/admin/home_banners/#{banner.id}", params: {
      home_banner: banner_params(title: "", description: "تعديل غير صالح")
    }

    expect(response).to have_http_status(:unprocessable_content)
    expect(banner.reload).to have_attributes(title: "قديم", description: nil)
    expect(banner.image).to be_attached
    expect(banner.image.blob.id).to eq(old_blob_id)
  end

  it "adds a video to a banner, shows it, and removes it again" do
    banner = create(:home_banner)

    patch "/admin/home_banners/#{banner.id}", params: { home_banner: { video: fixture_file_upload("banner.mp4", "video/mp4") } }
    expect(response).to redirect_to("/admin/home_banners")
    expect(banner.reload.video).to be_attached

    get "/admin/home_banners/#{banner.id}/edit"
    expect(response.body).to include("<video")

    patch "/admin/home_banners/#{banner.id}", params: { home_banner: { remove_video: "1" } }
    expect(response).to redirect_to("/admin/home_banners")
    expect(banner.reload.video).not_to be_attached
    expect(banner.image).to be_attached
  end

  it "refuses a video that is not an MP4" do
    banner = create(:home_banner)

    patch "/admin/home_banners/#{banner.id}", params: { home_banner: { video: fixture_file_upload("receipt.png", "image/png") } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include(I18n.t("errors.api.invalid_video_type"))
    expect(banner.reload.video).not_to be_attached
  end

  it "deletes a banner" do
    banner = create(:home_banner)

    expect { delete "/admin/home_banners/#{banner.id}" }.to change(HomeBanner, :count).by(-1)
    expect(response).to redirect_to("/admin/home_banners")
  end

  it "blocks unauthenticated requests to read and modify banners" do
    delete "/admin/logout"
    banner = create(:home_banner)
    requests = [
      -> { get "/admin/home_banners/new" },
      -> { post "/admin/home_banners", params: { home_banner: banner_params } },
      -> { get "/admin/home_banners/#{banner.id}/edit" },
      -> { patch "/admin/home_banners/#{banner.id}", params: { home_banner: { title: "غير مصرح" } } },
      -> { delete "/admin/home_banners/#{banner.id}" }
    ]

    requests.each do |request|
      request.call
      expect(response).to redirect_to("/admin/login")
    end

    expect(banner.reload.title).not_to eq("غير مصرح")
  end

  it "lets reviewers read the list but blocks every management action" do
    sign_in_admin(create(:user, :admin, password: "password123"))
    banner = create(:home_banner)
    requests = [
      -> { get "/admin/home_banners/new" },
      -> { post "/admin/home_banners", params: { home_banner: banner_params } },
      -> { get "/admin/home_banners/#{banner.id}/edit" },
      -> { patch "/admin/home_banners/#{banner.id}", params: { home_banner: { title: "غير مصرح" } } },
      -> { delete "/admin/home_banners/#{banner.id}" }
    ]

    requests.each do |request|
      request.call
      expect(response).to redirect_to("/admin")
    end

    get "/admin/home_banners"
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("/admin/home_banners/new")

    expect(banner.reload.title).not_to eq("غير مصرح")
  end
end
