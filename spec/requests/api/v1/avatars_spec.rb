require "rails_helper"

RSpec.describe "Avatar API", type: :request do
  let(:user) { create(:user) }

  def upload(file, headers: auth_headers(user))
    put "/api/v1/me/avatar", params: { avatar: file }, headers:
  end

  def png = fixture_file_upload("receipt.png", "image/png")

  it "stores the picture and answers with the user and a public avatar_url" do
    upload(png)

    expect(response).to have_http_status(:ok)
    url = json.dig("data", "avatar_url")
    expect(url).to start_with("/rails/active_storage/")
    expect(json["data"]).to include("id" => user.id, "name" => user.name)

    get url # no token: image loaders fetch without the API's headers
    follow_redirect! while response.redirect?
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/png")
    expect(response.body).to eq(file_fixture("receipt.png").binread)
  end

  it "shows the picture in GET /me, and null before there is one" do
    get "/api/v1/me", headers: auth_headers(user)
    expect(json["data"]).to include("avatar_url" => nil)

    upload(png)
    get "/api/v1/me", headers: auth_headers(user)
    expect(json.dig("data", "avatar_url")).to be_present
  end

  it "gives a new picture a new URL" do
    upload(png)
    first = json.dig("data", "avatar_url")
    upload(png)

    expect(json.dig("data", "avatar_url")).not_to eq(first)
    expect(user.reload.avatar).to be_attached
  end

  it "rejects a file that is not an image, whatever type the client declares" do
    upload(fixture_file_upload("receipt.txt", "image/png"))

    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig("error", "code")).to eq("validation_failed")
    expect(json.dig("error", "details")).to have_key("avatar")
    expect(user.reload.avatar).not_to be_attached
  end

  it "rejects a picture over the size limit" do
    stub_const("User::AVATAR_MAX_SIZE", 10)
    upload(png)

    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig("error", "details", "avatar").first).to include("2MB")
  end

  it "answers 400 without the multipart part, or with a string in its place" do
    put "/api/v1/me/avatar", headers: auth_headers(user)
    expect(response).to have_http_status(:bad_request)

    put "/api/v1/me/avatar", params: { avatar: "not-a-file" }, headers: auth_headers(user)
    expect(response).to have_http_status(:bad_request)
  end

  it "removes the picture" do
    upload(png)
    delete "/api/v1/me/avatar", headers: auth_headers(user)

    expect(response).to have_http_status(:ok)
    expect(json["data"]).to include("avatar_url" => nil)
    expect(user.reload.avatar).not_to be_attached

    delete "/api/v1/me/avatar", headers: auth_headers(user)
    expect(response).to have_http_status(:ok)
  end

  it "needs a signed-in user" do
    upload(png, headers: {})
    expect(response).to have_http_status(:unauthorized)
  end

  it "is purged when the user deletes the account" do
    upload(png)
    delete "/api/v1/me", params: { password: "password123" }, headers: auth_headers(user), as: :json

    expect(response).to have_http_status(:no_content)
    expect(User.with_deleted.find(user.id).avatar).not_to be_attached
    expect(ActiveStorage::Blob.count).to eq(0)
  end
end
