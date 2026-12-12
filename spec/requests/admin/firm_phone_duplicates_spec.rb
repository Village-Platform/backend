require "rails_helper"

RSpec.describe "Admin duplicate firm phones", type: :request do
  # Saved before Firm normalized phones. A SQL string, since update_columns and hash update_all
  # both go through the normalizer.
  def legacy_firm(phone, **attributes)
    create(:firm, **attributes).tap { Firm.unscoped.where(id: _1.id).update_all([ "phone = ?", phone ]) }
  end

  let!(:older) { legacy_firm("+201012345678", name: "صيدلية النور") }
  let!(:newer) { create(:firm, :pending, name: "صيدلية النور الجديدة", phone: "01012345678") }
  let!(:deleted) do
    create(:firm, name: "مخبز قديم").tap(&:destroy).tap { Firm.unscoped.where(id: _1.id).update_all([ "phone = ?", "01012345678" ]) }
  end
  let!(:unique) { create(:firm, name: "نشاط سليم", phone: "01077777777") }
  let!(:no_phone) { [ legacy_firm(nil, name: "بلا رقم ١"), legacy_firm(nil, name: "بلا رقم ٢") ] }

  it "groups live firms by normalized number, before the rewrite has run" do
    groups = Firms::DuplicatePhones.groups

    expect(groups.map(&:phone)).to eq([ "01012345678" ])
    expect(groups.first.firms).to eq([ older, newer ])
  end

  it "lists them on the firm phones page with edit links for a super admin" do
    sign_in_admin

    get "/admin/firm_phones"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("أرقام مكررة", "صيدلية النور الجديدة", "/admin/firms/#{older.id}/edit",
                                     "/admin/firms/#{newer.id}/edit")
    expect(response.body).not_to include("نشاط سليم", "/admin/firms/#{deleted.id}", "بلا رقم")
  end

  it "shows the list to a reviewer without edit links to other people's firms" do
    sign_in_admin(create(:user, :admin, password: "password123"))

    get "/admin/firm_phones"

    expect(response.body).to include("صيدلية النور الجديدة")
    expect(response.body).not_to include("/admin/firms/#{newer.id}/edit")
  end

  it "says so when no number is shared" do
    newer.update!(phone: "01088888888")
    sign_in_admin

    get "/admin/firm_phones"

    expect(response.body).to include("مفيش أرقام مكررة.")
  end
end
