require "rails_helper"

RSpec.describe "Admin firm owner backfill", type: :request do
  include_context "firm owner backfill"

  context "as a super admin" do
    before { sign_in_admin }

    it "offers the staff accounts that own firms, linked from the firms page" do
      get "/admin/firms"
      expect(response.body).to include("/admin/firm_owner_backfills")

      get "/admin/firm_owner_backfills"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("حساب الإدارة · ")
      expect(response.body).not_to include("صيدلية أحمد") # nothing previewed before an account is picked
    end

    it "previews which firm goes to whom, without writing" do
      get "/admin/firm_owner_backfills", params: { owner_id: system.id }

      expect(response.body).to include("صيدلية أحمد", "مخبز منى", "هيبقى صاحب نشاط", "نقل 2 نشاط",
                                       "أرقام لأكتر من مستخدم", "رقم لاتنين", "توأم ١", "توأم ٢",
                                       "2 نشاط تاني رقمه مش متسجل")
      expect(response.body).not_to include("نشاط له صاحب", "نشاط محذوف")
      expect(to_buyer.reload.owner).to eq(system)
    end

    it "reassigns the matching firms and promotes plain users, and leaves the rest alone" do
      post "/admin/firm_owner_backfills", params: { owner_id: system.id }

      expect(response).to redirect_to("/admin/firm_owner_backfills?owner_id=#{system.id}")
      expect(flash[:notice]).to eq("تم نقل 2 نشاط لأصحابها.")
      expect(to_buyer.reload).to have_attributes(owner: buyer, status: "active")
      expect(buyer.reload).to be_firm_admin
      expect(to_firm_admin.reload.owner).to eq(firm_admin)
      expect(firm_admin.reload).to be_firm_admin

      [ staff_number, gone_number, ambiguous ].each { expect(_1.reload.owner).to eq(system) }
      expect(Firm.with_deleted.find(deleted_firm.id).owner).to eq(system)
      expect(owned.reload.owner).to eq(real_owner)
      expect(staff.reload).to be_admin
      expect(twins.map { _1.reload.role }).to eq(%w[ user user ])

      post "/admin/firm_owner_backfills", params: { owner_id: system.id }
      expect(flash[:notice]).to eq("مفيش أنشطة اتنقلت.")
    end

    it "refuses an account that is not staff" do
      post "/admin/firm_owner_backfills", params: { owner_id: real_owner.id }

      expect(response).to redirect_to("/admin")
      expect(owned.reload.owner).to eq(real_owner)
    end
  end

  context "as an admin (reviewer)" do
    before { sign_in_admin(create(:user, :admin, password: "password123")) }

    it "shows the preview without the button and refuses to apply it" do
      get "/admin/firm_owner_backfills", params: { owner_id: system.id }
      expect(response.body).to include("صيدلية أحمد")
      expect(response.body).not_to include("نقل 2 نشاط")

      post "/admin/firm_owner_backfills", params: { owner_id: system.id }

      expect(response).to redirect_to("/admin")
      expect(to_buyer.reload.owner).to eq(system)
    end
  end
end
