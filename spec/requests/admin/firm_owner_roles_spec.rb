require "rails_helper"

RSpec.describe "Admin firm owner roles", type: :request do
  let!(:single) { create(:user, name: "صاحب نشاط واحد").tap { create(:firm, owner: _1) } }
  let!(:many) { create(:user).tap { |u| create_list(:firm, 2, owner: u) } }
  let!(:none) { create(:user) }
  let!(:only_deleted) { create(:user).tap { create(:firm, owner: _1).destroy } }

  context "as a super admin" do
    before { sign_in_admin }

    it "lists and promotes only regular users with exactly one live firm" do
      get "/admin/firm_owner_roles"
      expect(response.body).to include("صاحب نشاط واحد", "ترقية 1 مستخدم")

      post "/admin/firm_owner_roles"

      expect(response).to redirect_to("/admin/firm_owner_roles")
      expect(single.reload).to be_firm_admin
      expect([ many, none, only_deleted ].map { _1.reload.role }).to all(eq("user"))

      post "/admin/firm_owner_roles"
      expect(flash[:notice]).to include("بالفعل")
    end
  end

  context "as an admin (reviewer)" do
    before { sign_in_admin(create(:user, :admin, password: "password123")) }

    it "refuses to apply" do
      post "/admin/firm_owner_roles"
      expect(response).to redirect_to("/admin")
      expect(single.reload).to be_user
    end
  end
end
