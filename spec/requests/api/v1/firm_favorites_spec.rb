require "rails_helper"

RSpec.describe "Firm favorites" do
  let(:user) { create(:user) }
  let(:firm) { create(:firm) }

  it "saves, lists and removes a firm, idempotently, and marks it in lists" do
    2.times { post "/api/v1/firms/#{firm.id}/favorite", headers: auth_headers(user) }
    expect(json["data"]).to eq("firm_id" => firm.id, "is_favorite" => true)
    expect(Favorite.where(user:, favoritable_type: "Firm").count).to eq(1)

    get "/api/v1/firms", headers: auth_headers(user)
    expect(json["data"].find { _1["id"] == firm.id }["is_favorite"]).to be(true)
    get "/api/v1/firms/#{firm.id}", headers: auth_headers(create(:user))
    expect(json.dig("data", "is_favorite")).to be(false)

    get "/api/v1/me/favorites/firms", headers: auth_headers(user)
    expect(json["data"].map { _1["id"] }).to eq([ firm.id ])

    delete "/api/v1/firms/#{firm.id}/favorite", headers: auth_headers(user)
    expect(json["data"]).to eq("firm_id" => firm.id, "is_favorite" => false)
    get "/api/v1/me/favorites/firms", headers: auth_headers(user)
    expect(json["data"]).to be_empty
  end

  it "leaves hidden firms out of the list" do
    Favorite.create!(user:, favoritable: firm)
    firm.update!(status: :suspended)
    get "/api/v1/me/favorites/firms", headers: auth_headers(user)
    expect(json["data"]).to be_empty
  end

  it "cannot save a firm the user cannot open" do
    hidden = create(:firm, :pending)
    post "/api/v1/firms/#{hidden.id}/favorite", headers: auth_headers(user)
    expect(response).to have_http_status(:not_found)
  end
end
