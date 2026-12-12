require "rails_helper"

RSpec.describe "Articles API", type: :request do
  let(:super_admin) { create(:user, :super_admin) }

  it "keeps the existing kind mappings and assigns deaths to 3" do
    expect(Article.kinds).to eq("news" => 0, "article" => 1, "announcement" => 2, "deaths" => 3)
  end

  it "lists only published articles, newest first" do
    create(:article, title: "Old", published_at: 2.days.ago)
    create(:article, title: "New", published_at: 1.hour.ago)
    create(:article, :draft, title: "Draft")
    create(:article, title: "Scheduled", published_at: 1.day.from_now)

    get "/api/v1/articles"

    expect(json["data"].map { _1["title"] }).to eq(%w[New Old])
  end

  it "filters by kind" do
    create(:article, kind: :news)
    create(:article, kind: :announcement, title: "Notice")

    get "/api/v1/articles", params: { kind: "announcement" }

    expect(json["data"].map { _1["title"] }).to eq([ "Notice" ])
  end

  it "filters and serializes death notices by kind" do
    create(:article, kind: :deaths, title: "Condolences")
    create(:article, kind: :news, title: "News")

    get "/api/v1/articles", params: { kind: "deaths" }

    expect(json["data"].map { _1["title"] }).to eq([ "Condolences" ])
    expect(json.dig("data", 0, "kind")).to eq("deaths")
  end

  it "creates and updates an article with the deaths kind" do
    author = super_admin
    headers = auth_headers(author)
    article_params = { title: "Condolences", body: "...", kind: "deaths" }

    post "/api/v1/articles", params: { article: article_params }, headers:, as: :json

    expect(response).to have_http_status(:created)
    expect(json.dig("data", "kind")).to eq("deaths")

    patch "/api/v1/articles/#{json.dig('data', 'id')}",
          params: { article: { kind: "deaths" } }, headers:, as: :json

    expect(response).to have_http_status(:ok)
    expect(json.dig("data", "kind")).to eq("deaths")
  end

  it "lets super admins publish" do
    post "/api/v1/articles",
         params: { article: { title: "خبر", body: "...", published_at: Time.current } },
         headers: auth_headers(super_admin), as: :json

    expect(response).to have_http_status(:created)
    expect(json.dig("data", "author", "id")).to eq(super_admin.id)
  end

  it "submits an unsubscribed firm admin's article for review" do
    post "/api/v1/articles", params: { article: { title: "x", body: "y" } },
                             headers: auth_headers(create(:user, :firm_admin)), as: :json

    expect(response).to have_http_status(:created)
    expect(json.dig("data", "review_status")).to eq("pending")
  end

  # Account deletion keeps the user's articles and leaves a soft-deleted tombstone as their author,
  # so the author association has to reach deleted users or the serializer finds no author.
  it "keeps serving an article whose author deleted their account" do
    author = create(:user, :firm_admin)
    article = create(:article, author:, title: "Kept")
    Users::DeleteAccount.call(user: author)
    reader = auth_headers(create(:user))

    get "/api/v1/articles", headers: reader

    expect(response).to have_http_status(:ok)
    expect(json["data"].map { _1["title"] }).to include("Kept")

    get "/api/v1/articles/#{article.id}", headers: reader

    expect(response).to have_http_status(:ok)
    expect(json.dig("data", "author")).to include("id" => author.id, "name" => Users::DeleteAccount::DELETED_NAME)
  end
end
