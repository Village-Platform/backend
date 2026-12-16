require "rails_helper"

RSpec.describe "Public profiles API", type: :request do
  let(:category) { create(:category) }
  let(:owner) { create(:user, :firm_admin, name: "Nour") }

  describe "GET /api/v1/users/:id" do
    it "shows a user who has a live firm, without private fields" do
      create(:firm, owner:, category:)
      create(:firm, :pending, owner:, category:)

      get "/api/v1/users/#{owner.id}"

      expect(response).to have_http_status(:ok)
      expect(json["data"]).to include("id" => owner.id, "name" => "Nour", "firms_count" => 1, "articles_count" => 0)
      expect(json["data"].keys).not_to include("phone", "email", "role", "token_version")
    end

    it "counts only published articles" do
      author = create(:user)
      create(:article, author:)
      create(:article, :pending, author:)

      get "/api/v1/users/#{author.id}"

      expect(json.dig("data", "articles_count")).to eq(1)
    end

    it "answers 404 for a user with nothing public, so ids cannot be walked to list accounts" do
      quiet = create(:user)
      create(:firm, :pending, owner: quiet, category:)

      get "/api/v1/users/#{quiet.id}"

      expect(response).to have_http_status(:not_found)
    end

    it "answers the same 404 for a deleted user and a missing id" do
      # Users::DeleteAccount soft-deletes even users who still own firms or articles.
      gone = create(:user)
      Users::DeleteAccount.call(user: gone)

      get "/api/v1/users/#{gone.id}"
      expect(response).to have_http_status(:not_found)

      get "/api/v1/users/0"
      expect(response).to have_http_status(:not_found)
    end

    it "lets users open their own profile even with nothing public" do
      me = create(:user)

      get "/api/v1/users/#{me.id}", headers: auth_headers(me)

      expect(response).to have_http_status(:ok)
    end
  end

  describe "the owner on a firm" do
    it "names a regular owner, without private fields" do
      firm = create(:firm, owner:, category:)

      get "/api/v1/firms/#{firm.id}"

      expect(json.dig("data", "owner")).to eq("id" => owner.id, "name" => "Nour", "verified" => false, "avatar_url" => nil)
    end

    it "leaves out staff owners (directory entries imported by the team)" do
      firm = create(:firm, owner: create(:user, :super_admin), category:)

      get "/api/v1/firms/#{firm.id}"

      expect(json.dig("data", "owner")).to be_nil
      expect(json.dig("data", "owner_id")).to eq(firm.owner_id) # unchanged for older apps
    end
  end

  describe "a profile's lists" do
    it "lists only the visible firms of one owner" do
      create(:firm, name: "Live", owner:, category:)
      create(:firm, :pending, name: "Pending", owner:, category:)
      create(:firm, name: "Someone else", category:)

      get "/api/v1/firms", params: { f: { owner_id_eq: owner.id } }

      expect(json["data"].map { _1["name"] }).to eq([ "Live" ])
    end

    it "lists only the published articles of one author" do
      author = create(:user)
      create(:article, title: "Out", author:)
      create(:article, :pending, title: "Waiting", author:)
      create(:article, title: "Other")

      get "/api/v1/articles", params: { f: { author_id_eq: author.id } }

      expect(json["data"].map { _1["title"] }).to eq([ "Out" ])
    end
  end
end
