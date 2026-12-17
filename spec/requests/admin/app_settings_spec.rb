require "rails_helper"

RSpec.describe "Admin app settings", type: :request do
  it "shows every setting, grouped, to a super admin" do
    sign_in_admin

    get "/admin/app_settings"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("الدعم", "تواصل معنا", "تطبيق أندرويد", "settings[support_vodafone_cash]")
  end

  it "saves the settings and the API serves them" do
    sign_in_admin

    patch "/admin/app_settings", params: { settings: {
      support_instapay: "aghour@instapay", support_vodafone_cash: "01012345678",
      contact_whatsapp: "01098765432", android_min_version_code: "57"
    } }

    expect(response).to redirect_to("/admin/app_settings")
    get "/api/v1/app_config"
    expect(json.dig("data", "support", "instapay")).to eq("aghour@instapay")
    expect(json.dig("data", "contact", "whatsapp")).to eq("01098765432")
    expect(json.dig("data", "android", "min_version_code")).to eq(57)
  end

  it "re-renders with the error and saves nothing when a value is invalid" do
    sign_in_admin

    patch "/admin/app_settings", params: { settings: { support_instapay: "aghour@instapay", contact_whatsapp: "123" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("رقم موبايل مصري")
    expect(AppSetting.count).to eq(0)
  end

  it "lets an admin read but not change them" do
    sign_in_admin(create(:user, :admin, password: "password123"))

    get "/admin/app_settings"
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include('value="حفظ"')

    patch "/admin/app_settings", params: { settings: { support_instapay: "x@instapay" } }
    expect(AppSetting.count).to eq(0)
  end
end
