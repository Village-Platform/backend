require "rails_helper"

RSpec.describe "Admin bulk actions and row menus", type: :request do
  let(:author) { create(:user) }

  context "as a super admin" do
    let!(:super_admin) { sign_in_admin }

    it "approves the selected firms through the review service and counts the ones it skips" do
      pending_firms = create_list(:firm, 2, :pending, owner: author)
      active = create(:firm)

      patch "/admin/firms/bulk_approve", params: { ids: pending_firms.map(&:id) + [ active.id ] }

      expect(pending_firms.map { |firm| firm.reload.status }).to all(eq("active"))
      expect(pending_firms.map(&:reviewed_by)).to all(eq(super_admin))
      expect(Notification.where(user: author, kind: :firm_approved).count).to eq(2)
      expect(flash[:notice]).to eq("تم اعتماد 2 من 3.")
    end

    it "approves the selected articles" do
      articles = create_list(:article, 2, :pending, author:, published_at: nil)

      patch "/admin/articles/bulk_approve", params: { ids: articles.map(&:id) }

      expect(articles.map { |article| article.reload.review_status }).to all(eq("approved"))
      expect(flash[:notice]).to eq("تم اعتماد 2 من 2.")
    end

    it "soft-deletes the selected firms and never hard-deletes one already in the bin" do
      firms = create_list(:firm, 2)
      binned = create(:firm)
      binned.destroy

      delete "/admin/firms/bulk_destroy", params: { ids: firms.map(&:id) + [ binned.id ] }

      expect(Firm.where(id: firms.map(&:id))).to be_empty
      expect(Firm.with_deleted.where(id: firms.map(&:id)).count).to eq(2)
      expect(Firm.with_deleted.exists?(binned.id)).to be(true)
      expect(flash[:notice]).to eq("تم حذف 2 من 3.")
    end

    it "deletes the selected articles, devices and subscriptions" do
      article = create(:article)
      device = create(:device)
      subscription = create(:subscription)

      delete "/admin/articles/bulk_destroy", params: { ids: [ article.id ] }
      delete "/admin/devices/bulk_destroy", params: { ids: [ device.id ] }
      delete "/admin/subscriptions/bulk_destroy", params: { ids: [ subscription.id ] }

      expect(Article.exists?(article.id)).to be(false)
      expect(Device.exists?(device.id)).to be(false)
      expect(Subscription.exists?(subscription.id)).to be(false)
    end

    it "never deletes the signed-in admin with the others" do
      user = create(:user)

      delete "/admin/users/bulk_destroy", params: { ids: [ user.id, super_admin.id ] }

      expect(User.exists?(user.id)).to be(false)
      expect(User.exists?(super_admin.id)).to be(true)
      expect(flash[:notice]).to eq("تم حذف 1 من 2.")
    end

    it "says so when nothing was selected, and ignores junk ids" do
      delete "/admin/firms/bulk_destroy", params: { ids: [ "", "abc" ] }

      expect(response).to redirect_to("/admin/firms")
      expect(flash[:alert]).to eq("لم يتم تحديد أي عنصر.")
    end

    it "shows one row menu per row and the bulk bar on index pages" do
      create(:firm, :pending, owner: author)

      get "/admin/firms"

      expect(response.body).to include("row-menu")
      expect(response.body).to include("/admin/firms/bulk_approve")
      expect(response.body).to include("/admin/firms/bulk_destroy")
      expect(response.body).to include('name="ids[]"')
    end

    it "has no bulk bar in the deleted list, where a delete would be permanent" do
      create(:firm).destroy

      get "/admin/firms", params: { deleted: "only" }

      expect(response.body).not_to include("bulk_destroy")
    end
  end

  context "as an admin (reviewer)" do
    before { sign_in_admin(create(:user, :admin, password: "password123")) }

    it "bulk approves submissions" do
      firm = create(:firm, :pending, owner: author)

      patch "/admin/firms/bulk_approve", params: { ids: [ firm.id ] }

      expect(firm.reload).to be_active
    end

    it "cannot bulk delete anything" do
      firm = create(:firm)
      user = create(:user)

      delete "/admin/firms/bulk_destroy", params: { ids: [ firm.id ] }
      expect(response).to redirect_to("/admin")
      delete "/admin/users/bulk_destroy", params: { ids: [ user.id ] }
      expect(response).to redirect_to("/admin")

      expect(Firm.exists?(firm.id)).to be(true)
      expect(User.exists?(user.id)).to be(true)
    end

    it "sees bulk approve but not bulk delete" do
      create(:firm, :pending, owner: author)

      get "/admin/firms"

      expect(response.body).to include("/admin/firms/bulk_approve")
      expect(response.body).not_to include("bulk_destroy")

      get "/admin/users"
      expect(response.body).not_to include('name="ids[]"')
    end
  end
end
