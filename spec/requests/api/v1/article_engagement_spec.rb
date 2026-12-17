require "rails_helper"

RSpec.describe "Article engagement: favorites, reactions, comments" do
  let(:user) { create(:user) }
  let(:other) { create(:user) }
  let(:reviewer) { create(:user, :admin) }
  let(:article) { create(:article) }
  let(:guest_headers) { { "Authorization" => "Bearer #{JsonWebToken.encode({ typ: 'guest' })}" } }

  describe "favorites" do
    it "saves, lists and removes an article, idempotently" do
      2.times { post "/api/v1/articles/#{article.id}/favorite", headers: auth_headers(user) }
      expect(response).to have_http_status(:ok)
      expect(json["data"]).to eq("article_id" => article.id, "is_favorite" => true)
      expect(Favorite.where(user:, favoritable_type: "Article").count).to eq(1)

      get "/api/v1/articles/#{article.id}", headers: auth_headers(user)
      expect(json.dig("data", "is_favorite")).to be(true)
      get "/api/v1/articles/#{article.id}", headers: auth_headers(other)
      expect(json.dig("data", "is_favorite")).to be(false)

      get "/api/v1/me/favorites/articles", headers: auth_headers(user)
      expect(json["data"].map { _1["id"] }).to eq([ article.id ])
      expect(json["data"].first["is_favorite"]).to be(true)

      2.times { delete "/api/v1/articles/#{article.id}/favorite", headers: auth_headers(user) }
      expect(json["data"]).to eq("article_id" => article.id, "is_favorite" => false)
      get "/api/v1/me/favorites/articles", headers: auth_headers(user)
      expect(json["data"]).to be_empty
    end

    it "leaves unpublished articles out of the list" do
      Favorite.create!(user:, favoritable: article)
      article.update!(review_status: :pending)
      get "/api/v1/me/favorites/articles", headers: auth_headers(user)
      expect(json["data"]).to be_empty
    end

    it "needs a signed-in user" do
      post "/api/v1/articles/#{article.id}/favorite", headers: guest_headers
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "reactions" do
    it "sets, changes and removes the user's one reaction" do
      put "/api/v1/articles/#{article.id}/reaction", params: { kind: "like" }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:ok)
      expect(json["data"]).to include("reactions" => { "like" => 1, "love" => 0, "pray" => 0 },
                                      "reactions_count" => 1, "my_reaction" => "like")

      put "/api/v1/articles/#{article.id}/reaction", params: { kind: "pray" }, headers: auth_headers(user), as: :json
      put "/api/v1/articles/#{article.id}/reaction", params: { kind: "pray" }, headers: auth_headers(other), as: :json
      expect(Reaction.where(reactable: article).count).to eq(2)

      get "/api/v1/articles", headers: auth_headers(user)
      item = json["data"].find { _1["id"] == article.id }
      expect(item).to include("reactions" => { "like" => 0, "love" => 0, "pray" => 2 },
                              "reactions_count" => 2, "my_reaction" => "pray")

      delete "/api/v1/articles/#{article.id}/reaction", headers: auth_headers(user)
      expect(json["data"]).to include("reactions_count" => 1, "my_reaction" => nil)
    end

    it "rejects an unknown kind" do
      put "/api/v1/articles/#{article.id}/reaction", params: { kind: "angry" }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:bad_request)
    end

    it "is closed on an article that is not published, even for its author" do
      draft = create(:article, :pending, author: user)
      put "/api/v1/articles/#{draft.id}/reaction", params: { kind: "like" }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:forbidden)
    end

    it "shows zero counts and no reaction to guests, and tells them they cannot react" do
      create(:comment, commentable: article)
      get "/api/v1/articles/#{article.id}", headers: guest_headers
      expect(json["data"]).to include("reactions_count" => 0, "my_reaction" => nil, "comments_count" => 1,
                                      "is_favorite" => false)
      expect(json.dig("data", "can")).to include("favorite" => false, "react" => false, "comment" => false)
    end
  end

  describe "comments" do
    it "lets anyone read them, oldest first, with the author's controls" do
      first = create(:comment, commentable: article, user:, created_at: 2.minutes.ago)
      second = create(:comment, commentable: article, user: other)

      get "/api/v1/articles/#{article.id}/comments", headers: auth_headers(user)
      expect(json["data"].map { _1["id"] }).to eq([ first.id, second.id ])
      expect(json["data"].first).to include("body" => "تعليق", "can" => { "update" => true, "destroy" => true })
      expect(json["data"].first["author"]).to include("id" => user.id)
      expect(json["data"].first).to include("commentable_type" => "article", "commentable_id" => article.id)
      expect(json["data"].second["can"]).to eq("update" => false, "destroy" => false)

      get "/api/v1/articles/#{article.id}/comments", headers: guest_headers
      expect(response).to have_http_status(:ok)
    end

    it "creates, edits and deletes a comment, keeping comments_count right" do
      post "/api/v1/articles/#{article.id}/comments", params: { body: "  مبروك  " }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:created)
      id = json.dig("data", "id")
      expect(json.dig("data", "body")).to eq("مبروك")
      expect(article.reload.comments_count).to eq(1)

      patch "/api/v1/articles/#{article.id}/comments/#{id}", params: { body: "ألف مبروك" }, headers: auth_headers(user), as: :json
      expect(json.dig("data", "body")).to eq("ألف مبروك")

      delete "/api/v1/articles/#{article.id}/comments/#{id}", headers: auth_headers(user)
      expect(response).to have_http_status(:no_content)
      expect(article.reload.comments_count).to eq(0)
      expect(Comment.with_deleted.find(id)).to be_deleted
    end

    it "lets only the author edit, and the author or a reviewer delete" do
      comment = create(:comment, commentable: article, user:)
      patch "/api/v1/articles/#{article.id}/comments/#{comment.id}", params: { body: "x" }, headers: auth_headers(other), as: :json
      expect(response).to have_http_status(:forbidden)
      delete "/api/v1/articles/#{article.id}/comments/#{comment.id}", headers: auth_headers(other)
      expect(response).to have_http_status(:forbidden)

      delete "/api/v1/articles/#{article.id}/comments/#{comment.id}", headers: auth_headers(reviewer)
      expect(response).to have_http_status(:no_content)
    end

    it "refuses empty or overlong comments" do
      post "/api/v1/articles/#{article.id}/comments", params: { body: "   " }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:unprocessable_content).or have_http_status(:bad_request)
      post "/api/v1/articles/#{article.id}/comments", params: { body: "x" * 1001 }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "is closed to guests and on unpublished articles" do
      post "/api/v1/articles/#{article.id}/comments", params: { body: "hi" }, headers: guest_headers, as: :json
      expect(response).to have_http_status(:unauthorized)

      draft = create(:article, :pending, author: user)
      post "/api/v1/articles/#{draft.id}/comments", params: { body: "hi" }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:forbidden)
    end

    it "hides the comments of an article the user cannot open" do
      draft = create(:article, :pending)
      get "/api/v1/articles/#{draft.id}/comments", headers: auth_headers(user)
      expect(response).to have_http_status(:not_found)
    end
  end
end
