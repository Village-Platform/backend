require "rails_helper"

RSpec.describe "Admin dashboard login", type: :request do
  let(:super_admin) { create(:user, :super_admin, phone: "01000000001", password: "password123") }

  it "renders the Arabic RTL login page" do
    get "/admin/login"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('dir="rtl"')
    # One centred card: the scene image beside the form is gone.
    expect(Nokogiri::HTML(response.body).at_css(".auth-visual")).to be_nil
  end

  it "redirects guests to the login page" do
    get "/admin"
    expect(response).to redirect_to("/admin/login")
  end

  it "signs in a super admin and opens the dashboard" do
    post "/admin/login", params: { phone: super_admin.phone, password: "password123" }
    expect(response).to redirect_to("/admin")

    get "/admin"
    expect(response).to have_http_status(:ok)
  end

  it "refuses non super admins even with the right password" do
    owner = create(:user, :firm_admin, password: "password123")

    post "/admin/login", params: { phone: owner.phone, password: "password123" }

    expect(response).to have_http_status(:unprocessable_content)
    get "/admin"
    expect(response).to redirect_to("/admin/login")
  end

  it "refuses a wrong password" do
    post "/admin/login", params: { phone: super_admin.phone, password: "wrong-pass" }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "keeps the reviewer signed in for a week, then asks again" do
    sign_in_admin(super_admin)

    travel 6.days do
      get "/admin"
      expect(response).to have_http_status(:ok)
    end

    travel 1.week + 1.minute do
      get "/admin"
      expect(response).to redirect_to("/admin/login")
    end
  end

  it "keeps the cookie when the browser closes" do
    post "/admin/login", params: { phone: super_admin.phone, password: "password123" }

    cookie = Array(response.headers["Set-Cookie"]).join("\n")[/_aghour_admin_session=[^\n]*/]
    expect(cookie).to match(/expires=/i)
  end

  it "loses access when demoted" do
    sign_in_admin(super_admin)
    super_admin.update!(role: :user)

    get "/admin"
    expect(response).to redirect_to("/admin/login")
  end

  it "signs out" do
    sign_in_admin(super_admin)
    delete "/admin/logout"

    get "/admin"
    expect(response).to redirect_to("/admin/login")
  end
end
