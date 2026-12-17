require "rails_helper"

# Every table of records offers the same row selection and the same bulk bar for its model,
# on the model's own index page and wherever the model is listed under another record.
RSpec.describe "Admin bulk bars for every model", type: :request do
  def page = Nokogiri::HTML(response.body)
  def form_ids = page.css("[data-bulk-bar]").map { _1["id"] }

  describe "as a super admin" do
    let!(:admin) { sign_in_admin }

    it "publishes and removes listings in bulk through the review service" do
      pending_one = create(:listing)
      other = create(:listing)

      patch "/admin/listings/bulk_approve", params: { ids: [ pending_one.id ] }
      expect(pending_one.reload).to be_active

      delete "/admin/listings/bulk_destroy", params: { ids: [ other.id ] }
      expect(Listing.exists?(other.id)).to be(false)
    end

    it "activates, deactivates and deletes categories in bulk" do
      category = create(:category, active: false)

      patch "/admin/categories/bulk_activate", params: { ids: [ category.id ] }
      expect(category.reload.active).to be(true)

      patch "/admin/categories/bulk_deactivate", params: { ids: [ category.id ] }
      expect(category.reload.active).to be(false)

      delete "/admin/categories/bulk_destroy", params: { ids: [ category.id ] }
      expect(Category.exists?(category.id)).to be(false)
    end

    it "keeps a category with firms, as its row delete does" do
      category = create(:category)
      create(:firm, category:)

      delete "/admin/categories/bulk_destroy", params: { ids: [ category.id ] }

      expect(Category.exists?(category.id)).to be(true)
      expect(flash[:alert]).to be_present
    end

    it "switches and deletes feature flags in bulk" do
      flag = create(:feature_flag, enabled: false)

      patch "/admin/feature_flags/bulk_enable", params: { ids: [ flag.id ] }
      expect(flag.reload.enabled).to be(true)

      patch "/admin/feature_flags/bulk_disable", params: { ids: [ flag.id ] }
      expect(flag.reload.enabled).to be(false)

      delete "/admin/feature_flags/bulk_destroy", params: { ids: [ flag.id ] }
      expect(FeatureFlag.exists?(flag.id)).to be(false)
    end

    it "never deletes the system topic in bulk" do
      topic = create(:topic)
      system = Topic.everyone

      delete "/admin/topics/bulk_destroy", params: { ids: [ topic.id, system.id ] }

      expect(Topic.exists?(topic.id)).to be(false)
      expect(Topic.exists?(system.id)).to be(true)
    end

    it "cancels only scheduled campaigns" do
      scheduled = create(:notification_campaign)

      patch "/admin/notification_campaigns/bulk_cancel", params: { ids: [ scheduled.id ] }

      expect(scheduled.reload).to be_canceled
    end

    it "deletes banners and firm ads in bulk" do
      banner = create(:home_banner)
      ad = create(:firm_advertisement)

      delete "/admin/home_banners/bulk_destroy", params: { ids: [ banner.id ] }
      delete "/admin/firm_advertisements/bulk_destroy", params: { ids: [ ad.id ] }

      expect(HomeBanner.exists?(banner.id)).to be(false)
      expect(FirmAdvertisement.exists?(ad.id)).to be(false)
    end

    it "restores soft-deleted firms, articles and users in bulk" do
      firm = create(:firm).tap(&:destroy)
      article = create(:article).tap(&:destroy)
      user = create(:user).tap(&:destroy)

      patch "/admin/firms/bulk_restore", params: { ids: [ firm.id ] }
      patch "/admin/articles/bulk_restore", params: { ids: [ article.id ] }
      patch "/admin/users/bulk_restore", params: { ids: [ user.id ] }

      expect([ firm, article, user ].map { _1.reload.deleted? }).to all(be(false))
    end

    it "adds and removes topic members in bulk" do
      topic = create(:topic)
      users = create_list(:user, 2)

      post "/admin/topics/#{topic.id}/members/bulk_create", params: { ids: users.map(&:id) }
      expect(topic.topic_subscriptions.pluck(:user_id)).to match_array(users.map(&:id))

      delete "/admin/topics/#{topic.id}/members/bulk_destroy", params: { ids: [ users.first.id ] }
      expect(topic.topic_subscriptions.pluck(:user_id)).to eq([ users.last.id ])
    end

    it "gives the same firms bar on the index, a category's tab and a user's tab" do
      category = create(:category)
      firm = create(:firm, category:)

      [ "/admin/firms", "/admin/categories/#{category.id}?tab=firms", "/admin/users/#{firm.owner.id}?tab=firms" ].each do |path|
        get path
        bar = page.css("[data-bulk-bar]").find { _1.at_css("[formaction='/admin/firms/bulk_approve']") }
        expect(bar).to be_present, path
        expect(bar.at_css("[formaction='/admin/firms/bulk_destroy']")).to be_present
        expect(page.css("input[name='ids[]'][form='#{bar['id']}']").map { _1["value"] }).to include(firm.id.to_s)
      end
    end

    it "makes rows selectable on index pages that had no selection" do
      create(:category)
      create(:feature_flag)
      create(:topic)
      create(:home_banner)

      %w[ categories feature_flags topics home_banners ].each do |kind|
        get "/admin/#{kind}"
        expect(form_ids).to include("#{kind}-bulk"), kind
        expect(page.css("input[name='ids[]'][form='#{kind}-bulk']")).not_to be_empty
      end
    end

    it "selects rows in tabs that have no bulk action, with the count only" do
      article = create(:article)
      create(:comment, commentable: article)

      get "/admin/articles/#{article.id}", params: { tab: "comments" }

      bar = page.at_css("#tab-comments-bulk")
      expect(bar).to be_present
      expect(bar.css("[data-bulk-action]")).to be_empty
      expect(page.css("input[name='ids[]'][form='tab-comments-bulk']").size).to eq(1)
    end
  end
end
