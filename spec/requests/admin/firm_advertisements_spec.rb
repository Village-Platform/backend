require "rails_helper"

RSpec.describe "Admin firm advertisements", type: :request do
  let!(:super_admin) { sign_in_admin }

  it "lists placements by position and newest id first for ties, with firm eligibility" do
    hidden_firm = create(:firm, :pending, name: "نشاط قيد المراجعة")
    later = create(:firm_advertisement, position: 2)
    first = create(:firm_advertisement, position: 1)
    second = create(:firm_advertisement, position: 1)
    hidden_ad = create(:firm_advertisement, firm: hidden_firm, active: true)

    get "/admin/firm_advertisements"

    expect(response).to have_http_status(:ok)
    expect(response.body.index(second.firm.name)).to be < response.body.index(first.firm.name)
    expect(response.body.index(first.firm.name)).to be < response.body.index(later.firm.name)
    expect(response.body).to include("نشاط قيد المراجعة", "ظاهر للجمهور", "لا")
    expect(FirmAdvertisement.for_visible_firms).not_to include(hidden_ad)
  end

  it "creates and updates an advertisement using existing firms only" do
    firm = create(:firm, name: "نشاط موجود")
    replacement_firm = create(:firm, name: "نشاط آخر")
    firm_count = Firm.count

    get "/admin/firm_advertisements/new"
    expect(response.body).to include("#{firm.name} — #{firm.category.name}", "ظاهر")

    expect {
      post "/admin/firm_advertisements", params: {
        firm_advertisement: { firm_id: firm.id, active: "1", position: 3 }
      }
    }.to change(FirmAdvertisement, :count).by(1)
    advertisement = FirmAdvertisement.last
    expect(advertisement.firm).to eq(firm)
    expect(Firm.count).to eq(firm_count)

    patch "/admin/firm_advertisements/#{advertisement.id}", params: {
      firm_advertisement: { firm_id: replacement_firm.id, active: "0", position: 7 }
    }

    expect(response).to redirect_to("/admin/firm_advertisements")
    expect(advertisement.reload).to have_attributes(firm_id: replacement_firm.id, active: false, position: 7)
    expect(Firm.count).to eq(firm_count)
  end

  it "rejects a second active placement for the same firm" do
    firm = create(:firm)
    create(:firm_advertisement, firm:)

    expect {
      post "/admin/firm_advertisements", params: {
        firm_advertisement: { firm_id: firm.id, active: "1", position: 2 }
      }
    }.not_to change(FirmAdvertisement, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("تعذّر الحفظ")
  end

  it "deletes only the advertisement and leaves its firm and images unchanged" do
    firm = create(:firm)
    firm.attachments.attach(io: file_fixture("receipt.png").open, filename: "firm.png", content_type: "image/png")
    advertisement = create(:firm_advertisement, firm:)
    firm_attributes = firm.attributes
    attachment_ids = firm.attachments.map(&:id)

    expect { delete "/admin/firm_advertisements/#{advertisement.id}" }.to change(FirmAdvertisement, :count).by(-1)

    expect(response).to redirect_to("/admin/firm_advertisements")
    expect(firm.reload.attributes).to eq(firm_attributes)
    expect(firm.attachments.map(&:id)).to eq(attachment_ids)
  end

  it "blocks unauthenticated requests to read and modify placements" do
    delete "/admin/logout"
    advertisement = create(:firm_advertisement)
    requests = [
      -> { get "/admin/firm_advertisements/new" },
      -> { post "/admin/firm_advertisements", params: { firm_advertisement: { firm_id: advertisement.firm_id } } },
      -> { get "/admin/firm_advertisements/#{advertisement.id}/edit" },
      -> { patch "/admin/firm_advertisements/#{advertisement.id}", params: { firm_advertisement: { position: 99 } } },
      -> { delete "/admin/firm_advertisements/#{advertisement.id}" }
    ]

    requests.each do |request|
      request.call
      expect(response).to redirect_to("/admin/login")
    end

    expect(advertisement.reload.position).to eq(0)
  end

  it "lets reviewers read the list but blocks every management action" do
    sign_in_admin(create(:user, :admin, password: "password123"))
    advertisement = create(:firm_advertisement)
    requests = [
      -> { get "/admin/firm_advertisements/new" },
      -> { post "/admin/firm_advertisements", params: { firm_advertisement: { firm_id: advertisement.firm_id } } },
      -> { get "/admin/firm_advertisements/#{advertisement.id}/edit" },
      -> { patch "/admin/firm_advertisements/#{advertisement.id}", params: { firm_advertisement: { position: 99 } } },
      -> { delete "/admin/firm_advertisements/#{advertisement.id}" }
    ]

    requests.each do |request|
      request.call
      expect(response).to redirect_to("/admin")
    end

    get "/admin/firm_advertisements"
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("/admin/firm_advertisements/new")

    expect(advertisement.reload.position).to eq(0)
  end
end
