require "rails_helper"

# Firm ads (FirmAdvertisement) show first when a list is narrowed to categories, tagged
# `advertised` for the apps' «إعلان» label; nowhere else.
RSpec.describe "Firm ads at the top of their category", type: :request do
  def ids = json["data"].map { |row| row["id"] }
  def advertised = json["data"].select { |row| row["advertised"] }.map { |row| row["id"] }

  let(:category) { create(:category) }
  let!(:plain) { create(:firm, category:, name: "أ مكان") }
  let!(:second_ad) { create(:firm, category:, name: "ب مكان") }
  let!(:first_ad) { create(:firm, category:, name: "ت مكان") }

  before do
    create(:firm_advertisement, firm: second_ad, position: 2)
    create(:firm_advertisement, firm: first_ad, position: 1)
  end

  it "puts the category's ads first, in the ads' order, then the rest by name" do
    get "/api/v1/firms", params: { f: { category_id_in: [ category.id ] } }

    expect(ids).to eq([ first_ad.id, second_ad.id, plain.id ])
    expect(advertised).to eq([ first_ad.id, second_ad.id ])
  end

  it "does the same for ?category_id= and /categories/:id/firms" do
    get "/api/v1/firms", params: { category_id: category.id }
    expect(ids.first).to eq(first_ad.id)

    get "/api/v1/categories/#{category.id}/firms"
    expect(ids.first).to eq(first_ad.id)
    expect(advertised).to contain_exactly(first_ad.id, second_ad.id)
  end

  it "ignores inactive ads" do
    FirmAdvertisement.find_by(firm: first_ad).update!(active: false)

    get "/api/v1/firms", params: { category_id: category.id }

    expect(ids).to eq([ second_ad.id, plain.id, first_ad.id ])
    expect(advertised).to eq([ second_ad.id ])
  end

  it "keeps an explicit sort, without ad tags" do
    get "/api/v1/firms", params: { f: { category_id_in: [ category.id ], s: "name asc" } }

    expect(ids).to eq([ plain.id, second_ad.id, first_ad.id ])
    expect(advertised).to be_empty
  end

  it "does not tag or move ads outside a category" do
    get "/api/v1/firms"

    expect(advertised).to be_empty
    expect(ids).to eq([ plain.id, second_ad.id, first_ad.id ])
  end

  it "pages without repeating a firm" do
    get "/api/v1/firms", params: { category_id: category.id, per_page: 2, page: 1 }
    first_page = ids
    get "/api/v1/firms", params: { category_id: category.id, per_page: 2, page: 2 }

    expect(first_page + ids).to eq([ first_ad.id, second_ad.id, plain.id ])
  end
end
