require "rails_helper"

RSpec.describe "Admin firm phone normalization", type: :request do
  # Saved before Firm normalized phones. A SQL string, since update_columns and hash update_all
  # both go through the normalizer.
  def legacy_firm(phone, **attributes)
    create(:firm, **attributes).tap { Firm.unscoped.where(id: _1.id).update_all([ "phone = ?", phone ]) }
  end

  let!(:international) { legacy_firm("+201012345678", name: "صيدلية النور") }
  let!(:deleted) { legacy_firm("0020 10 9999 8888", name: "مخبز قديم").tap(&:destroy) }
  let!(:clean) { create(:firm, name: "نشاط سليم", phone: "01055555555") }

  context "as a super admin" do
    before { sign_in_admin }

    it "lists the phones that would change, deleted firms included, and links to it from the firms page" do
      get "/admin/firms"
      expect(response.body).to include("/admin/firm_phones")

      get "/admin/firm_phones"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("صيدلية النور", "+201012345678", "01012345678", "مخبز قديم", "توحيد 2 رقم")
      expect(response.body).not_to include("نشاط سليم")
      expect(international.reload.phone).to eq("+201012345678")
    end

    it "rewrites them without sending firms to review, then shows nothing left" do
      updated_at = international.updated_at

      post "/admin/firm_phones"

      expect(response).to redirect_to("/admin/firm_phones")
      expect(flash[:notice]).to eq("تم توحيد 2 رقم هاتف.")
      expect(international.reload).to have_attributes(phone: "01012345678", status: "active", updated_at:)
      expect(Firm.with_deleted.find(deleted.id).phone).to eq("01099998888")
      expect(clean.reload.phone).to eq("01055555555")

      follow_redirect!
      expect(response.body).to include("كل أرقام الأنشطة موحّدة")
      expect(response.body).not_to include(%(action="/admin/firm_phones"))

      post "/admin/firm_phones"
      expect(flash[:notice]).to eq("كل أرقام الأنشطة موحّدة بالفعل.")
    end
  end

  context "as an admin (reviewer)" do
    before { sign_in_admin(create(:user, :admin, password: "password123")) }

    it "shows the list without the button and refuses to apply it" do
      get "/admin/firm_phones"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("صيدلية النور")
      expect(Nokogiri::HTML(response.body).css("form.button_to[action='/admin/firm_phones']")).to be_empty

      post "/admin/firm_phones"

      expect(response).to redirect_to("/admin")
      expect(international.reload.phone).to eq("+201012345678")
    end
  end
end
