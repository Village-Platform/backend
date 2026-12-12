require "rails_helper"

# Admins are read-only on the dashboard except on what they own: their own firms and articles,
# under the same FirmPolicy / ArticlePolicy owner rule as the API.
RSpec.describe "Admins managing their own firms and articles", type: :request do
  let!(:admin) { sign_in_admin(create(:user, :admin, password: "password123")) }
  let(:topic) { create(:topic) }

  describe "their own firm" do
    let(:firm) { create(:firm, owner: admin) }

    it "opens the edit form without the owner, status and featured fields" do
      get "/admin/firms/#{firm.id}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("firm[owner_id]")
      expect(response.body).not_to include("firm[status]")
      expect(response.body).not_to include("firm[featured]")
    end

    it "updates the content but ignores owner, status and featured" do
      other = create(:user, :subscribed)

      patch "/admin/firms/#{firm.id}",
            params: { firm: { name: "اسم جديد", owner_id: other.id, status: "suspended", featured: "1" } }

      firm.reload
      expect(firm.name).to eq("اسم جديد")
      expect(firm.owner).to eq(admin)
      expect(firm).to be_active
      expect(firm.featured).to be_falsey
    end

    it "moves it to the deleted list" do
      delete "/admin/firms/#{firm.id}"

      expect(Firm.exists?(firm.id)).to be(false)
      expect(Firm.with_deleted.exists?(firm.id)).to be(true)
    end

    it "shows edit and delete on its page and in its row menu" do
      get "/admin/firms/#{firm.id}"
      expect(response.body).to include("/admin/firms/#{firm.id}/edit")

      get "/admin/firms"
      expect(response.body).to include("/admin/firms/#{firm.id}/edit")
    end
  end

  describe "their own article" do
    let(:article) { create(:article, author: admin) }

    it "updates the content but cannot attach a push topic" do
      patch "/admin/articles/#{article.id}",
            params: { article: { title: "عنوان جديد", notify_topic_id: topic.id } }

      article.reload
      expect(article.title).to eq("عنوان جديد")
      expect(article.notify_topic_id).to be_nil
    end

    it "moves it to the deleted list" do
      delete "/admin/articles/#{article.id}"

      expect(Article.exists?(article.id)).to be(false)
    end
  end

  describe "someone else's records" do
    let(:firm) { create(:firm) }
    let(:article) { create(:article) }

    it "cannot edit, update or delete them" do
      [
        -> { get "/admin/firms/#{firm.id}/edit" },
        -> { patch "/admin/firms/#{firm.id}", params: { firm: { name: "غير" } } },
        -> { delete "/admin/firms/#{firm.id}" },
        -> { get "/admin/articles/#{article.id}/edit" },
        -> { patch "/admin/articles/#{article.id}", params: { article: { title: "غير" } } },
        -> { delete "/admin/articles/#{article.id}" }
      ].each do |request|
        request.call
        expect(response).to redirect_to("/admin")
      end

      expect(firm.reload.name).not_to eq("غير")
      expect(article.reload.title).not_to eq("غير")
      expect(Firm.exists?(firm.id)).to be(true)
      expect(Article.exists?(article.id)).to be(true)
    end

    it "shows no edit link for them" do
      get "/admin/firms/#{firm.id}"

      expect(response.body).not_to include("/admin/firms/#{firm.id}/edit")
    end
  end

  it "still cannot suspend, even their own firm" do
    firm = create(:firm, owner: admin)

    patch "/admin/firms/#{firm.id}/suspend"
    expect(response).to redirect_to("/admin")
    expect(firm.reload).to be_active
  end

  it "keeps the super admin's full control, including the locked fields" do
    sign_in_admin
    firm = create(:firm)
    other = create(:user, :subscribed)

    patch "/admin/firms/#{firm.id}", params: { firm: { owner_id: other.id, featured: "1" } }

    expect(firm.reload.owner).to eq(other)
    expect(firm.featured).to be_truthy
  end
end
