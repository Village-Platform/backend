require "rails_helper"

# Titles are optional on articles and listings; the body / description stands in for them.
RSpec.describe "Optional titles" do
  let(:author) { create(:user, :super_admin) }
  let(:user) { create(:user) }

  it "publishes an article without a title" do
    post "/api/v1/articles", params: { article: { body: "تفاصيل كتير عن الخبر", kind: "news" } },
                             headers: auth_headers(author), as: :json

    expect(response).to have_http_status(:created)
    expect(json.dig("data", "title")).to eq("")
    expect(Article.last.display_title).to eq("تفاصيل كتير عن الخبر")
  end

  it "stores a blank title as none" do
    article = create(:article, title: "   ")
    expect(article.reload.title).to be_nil
  end

  describe Listing do
    it "is valid without a title when it has a description" do
      listing = build(:listing, title: nil, description: "تلاجة توشيبا ١٦ قدم")
      expect(listing).to be_valid
      expect(listing.display_title).to eq("تلاجة توشيبا ١٦ قدم")
    end

    it "needs a title or a description" do
      listing = build(:listing, title: " ", description: nil)
      expect(listing).not_to be_valid
      expect(listing.errors[:description]).to be_present
    end

    it "stays searchable without a title" do
      listing = create(:listing, :active, title: nil, description: "عجلة رالي")
      expect(Listing.visible.search("عجله")).to include(listing)
    end
  end

  it "tells the apps what the viewer may do with a listing" do
    listing = create(:listing, :active)

    get "/api/v1/listings/#{listing.id}", headers: auth_headers(user)
    expect(json.dig("data", "can")).to include("update" => false, "destroy" => false, "favorite" => true, "report" => true)

    get "/api/v1/listings/#{listing.id}", headers: auth_headers(listing.owner)
    expect(json.dig("data", "can")).to include("update" => true, "destroy" => true, "report" => false)
  end
end
