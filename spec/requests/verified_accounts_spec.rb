require "rails_helper"

# Issue #236: a verified badge on users, granted and removed by super admins only.
RSpec.describe "Verified accounts", type: :request do
  let(:user) { create(:user) }

  describe "PATCH /api/v1/admin/users/:id" do
    let(:super_admin) { create(:user, :super_admin) }

    it "lets a super admin verify and unverify a user" do
      patch "/api/v1/admin/users/#{user.id}", params: { user: { verified: true } },
                                              headers: auth_headers(super_admin), as: :json

      expect(response).to have_http_status(:ok)
      expect(json["data"]["verified"]).to be(true)
      expect(user.reload).to be_verified

      patch "/api/v1/admin/users/#{user.id}", params: { user: { verified: false } },
                                              headers: auth_headers(super_admin), as: :json

      expect(user.reload).not_to be_verified
    end

    it "rejects a null value instead of failing on the NOT NULL column" do
      patch "/api/v1/admin/users/#{user.id}", params: { user: { verified: nil } },
                                              headers: auth_headers(super_admin), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(user.reload).not_to be_verified
    end

    it "forbids reviewers and everyone else" do
      [ create(:user, :admin), create(:user, :firm_admin), user ].each do |caller|
        patch "/api/v1/admin/users/#{user.id}", params: { user: { verified: true } },
                                                headers: auth_headers(caller), as: :json

        expect(response).to have_http_status(:forbidden)
      end
      expect(user.reload).not_to be_verified
    end
  end

  describe "the user's own account" do
    it "shows the flag on /me but does not let the user set it" do
      get "/api/v1/me", headers: auth_headers(user)
      expect(json["data"]["verified"]).to be(false)

      patch "/api/v1/me", params: { user: { name: "New Name", verified: true } },
                          headers: auth_headers(user), as: :json

      expect(user.reload.name).to eq("New Name")
      expect(user).not_to be_verified
    end
  end

  describe "public appearances" do
    let(:owner) { create(:user, :firm_admin, verified: true) }

    it "shows the badge on the public profile and on a firm's owner" do
      firm = create(:firm, owner:, category: create(:category))

      get "/api/v1/users/#{owner.id}"
      expect(json["data"]["verified"]).to be(true)

      get "/api/v1/firms/#{firm.id}"
      expect(json["data"]["owner"]["verified"]).to be(true)
    end
  end

  describe "dashboard" do
    it "lets a super admin tick verified on the user form and shows the badge" do
      sign_in_admin

      get "/admin/users/#{user.id}/edit"
      expect(response.body).to include("user[verified]")

      patch "/admin/users/#{user.id}", params: { user: { verified: "1", password: "" } }
      expect(response).to redirect_to("/admin/users/#{user.id}")
      expect(user.reload).to be_verified

      get "/admin/users/#{user.id}"
      expect(response.body).to include("موثّق")

      unverified = create(:user, name: "Not Verified Person")
      get "/admin/users", params: { f: { verified_eq: "true" } }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(user.name)
      expect(response.body).not_to include(unverified.name)
    end

    it "does not let a reviewer change it" do
      sign_in_admin(create(:user, :admin, password: "password123"))

      patch "/admin/users/#{user.id}", params: { user: { verified: "1" } }

      expect(response).to redirect_to("/admin")
      expect(user.reload).not_to be_verified
    end
  end

  describe "one-click toggles in the dashboard" do
    it "lets a super admin verify and unverify a user from the user page" do
      sign_in_admin
      target = create(:user)

      patch "/admin/users/#{target.id}/toggle_verified"
      expect(response).to redirect_to("/admin/users/#{target.id}")
      expect(target.reload).to be_verified

      patch "/admin/users/#{target.id}/toggle_verified"
      expect(target.reload).not_to be_verified
    end

    it "lets a super admin verify a firm, and not a reviewer" do
      firm = create(:firm)
      sign_in_admin(create(:user, :admin, password: "password123"))
      patch "/admin/firms/#{firm.id}/toggle_verified"
      expect(response).to redirect_to("/admin")
      expect(firm.reload).not_to be_verified

      sign_in_admin
      patch "/admin/firms/#{firm.id}/toggle_verified"
      expect(firm.reload).to be_verified
      get "/admin/firms/#{firm.id}"
      expect(response.body).to include("إلغاء التوثيق")
    end

    it "keeps a reviewer from ticking verified on the firm form" do
      firm = create(:firm)
      sign_in_admin(create(:user, :admin, password: "password123"))

      patch "/admin/firms/#{firm.id}", params: { firm: { verified: "1", name: firm.name } }

      expect(firm.reload).not_to be_verified
    end
  end

  describe "verified firms in the API" do
    it "sends the flag on firms and on firm ads" do
      firm = create(:firm, verified: true)
      create(:firm_advertisement, firm:)

      get "/api/v1/firms/#{firm.id}"
      expect(json["data"]).to include("verified" => true)

      get "/api/v1/firm_ads"
      expect(json["data"].first["firm"]).to include("verified" => true)
    end
  end
end
