require "rails_helper"

RSpec.describe "Admin feature flags", type: :request do
  before { sign_in_admin }

  it "lists flags with a working toggle" do
    flag = create(:feature_flag, key: "beta_feature", description: "إظهار الباقات")

    get "/admin/feature_flags"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("beta_feature", "إظهار الباقات", "/admin/feature_flags/#{flag.id}/toggle")
  end

  it "shows who each flag is for" do
    create(:feature_flag, key: "open_one", for_everyone: true)
    create(:feature_flag, key: "tested_one", allowed_phones: "01012345678\n01112345678")

    get "/admin/feature_flags"

    expect(response.body).to include("لجميع المستخدمين", "2 رقم مسموح")
  end

  it "saves the phone list one number per line, normalized and without repeats" do
    flag = create(:feature_flag, key: "beta_feature")

    patch "/admin/feature_flags/#{flag.id}",
          params: { feature_flag: { for_everyone: "0", allowed_phones: "+20 10 1234 5678\r\n\r\n01012345678\r\n01199999999\r\n" } }

    expect(response).to redirect_to("/admin/feature_flags")
    expect(flag.reload).to have_attributes(allowed_phones: "01012345678\n01199999999", for_everyone: false)
  end

  it "saves the percent and the version and platform limits" do
    flag = create(:feature_flag, key: "beta_feature")

    patch "/admin/feature_flags/#{flag.id}",
          params: { feature_flag: { percent: "25", min_app_version: " 10.1.0 ", platforms: [ "", "android", "ios" ] } }

    expect(flag.reload).to have_attributes(percent: 25, min_app_version: "10.1.0", platforms: %w[ android ios ])
  end

  it "rejects a line that is not a phone number and shows it back" do
    flag = create(:feature_flag, key: "beta_feature")

    patch "/admin/feature_flags/#{flag.id}", params: { feature_flag: { allowed_phones: "01012345678\nabc" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("أرقام غير صالحة", "abc")
    expect(flag.reload.allowed_phones).to be_nil
  end

  it "turns a flag on for everyone with the checkbox, and the API follows" do
    flag = create(:feature_flag, key: "beta_feature", enabled: true)

    patch "/admin/feature_flags/#{flag.id}", params: { feature_flag: { for_everyone: "1" } }

    get "/api/v1/app_config"
    expect(json["data"]["features"]["beta_feature"]).to be(true)
  end

  it "toggles a flag on and off, and the API follows" do
    flag = create(:feature_flag, key: "beta_feature", enabled: false, for_everyone: true)

    patch "/admin/feature_flags/#{flag.id}/toggle"
    expect(response).to redirect_to("/admin/feature_flags")
    expect(flag.reload.enabled).to be(true)

    get "/api/v1/app_config"
    expect(json["data"]["features"]["beta_feature"]).to be(true)

    patch "/admin/feature_flags/#{flag.id}/toggle"
    expect(flag.reload.enabled).to be(false)
  end

  it "creates a flag and rejects an invalid or duplicate key" do
    post "/admin/feature_flags", params: { feature_flag: { key: "reviews", description: "التقييمات", enabled: "1" } }
    expect(response).to redirect_to("/admin/feature_flags")
    expect(FeatureFlag.find_by!(key: "reviews").enabled).to be(true)

    post "/admin/feature_flags", params: { feature_flag: { key: "Bad Key" } }
    expect(response).to have_http_status(:unprocessable_content)

    post "/admin/feature_flags", params: { feature_flag: { key: "reviews" } }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "never changes the key on update, because the apps read the flag by it" do
    flag = create(:feature_flag, key: "beta_feature")

    patch "/admin/feature_flags/#{flag.id}", params: { feature_flag: { key: "renamed", description: "جديد" } }

    expect(response).to redirect_to("/admin/feature_flags")
    expect(flag.reload).to have_attributes(key: "beta_feature", description: "جديد")
  end

  it "deletes a flag, which the API then reports as off" do
    flag = create(:feature_flag, key: "beta_feature", enabled: true)

    delete "/admin/feature_flags/#{flag.id}"

    expect(FeatureFlag.exists?(flag.id)).to be(false)
    get "/api/v1/app_config"
    expect(json["data"]["features"]).not_to have_key("beta_feature") # the apps read a missing flag as off
  end

  it "is closed to anyone who is not a signed-in super admin" do
    delete "/admin/logout"

    get "/admin/feature_flags"

    expect(response).to redirect_to("/admin/login")
  end
end
