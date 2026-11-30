require "rails_helper"

# Each event enqueues one SlackActivityJob(text, channel) after it has happened; failures do not.
RSpec.describe "Slack activity messages", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:user, :super_admin, password: "password123") }

  before { allow(SlackActivity).to receive(:webhook_url).and_return("https://hooks.slack.com/services/T0/B0/x") }

  def sign_in_with_password(user = admin)
    post "/admin/login", params: { phone: user.phone, password: "password123" }
  end

  def slack(text, channel = "activity")
    have_enqueued_job(SlackActivityJob).with(a_string_including(text), channel)
  end

  describe "sign-ups and sign-ins" do
    it "announces a registration, and not one that fails validation" do
      expect {
        post "/api/v1/auth/register", params: { user: { name: "Mona", phone: "01012345678", password: "password123" } }, as: :json
      }.to slack("🆕 New account: *Mona* (user, ****5678)")

      expect {
        post "/api/v1/auth/register", params: { user: { name: "", phone: "1", password: "x" } }, as: :json
      }.not_to have_enqueued_job(SlackActivityJob)
    end

    it "announces an app sign-in, and not a wrong password" do
      user = create(:user, password: "password123")

      expect {
        post "/api/v1/auth/login", params: { phone: user.phone, password: "password123" }, as: :json
      }.to slack("signed in to the app with password")

      expect {
        post "/api/v1/auth/login", params: { phone: user.phone, password: "wrong-pass" }, as: :json
      }.not_to have_enqueued_job(SlackActivityJob)
    end

    it "announces a dashboard password sign-in", reviewer_mfa: "off" do
      expect { sign_in_with_password }.to slack("signed in to the dashboard with password")
    end

    context "with two-factor", reviewer_mfa: "required" do
      it "waits for the code, then announces the sign-in" do
        credential = create(:totp_credential, :confirmed, user: admin)

        expect { sign_in_with_password }.not_to have_enqueued_job(SlackActivityJob)
        expect { post "/admin/second_factor", params: { otp: "000000" } }.not_to have_enqueued_job(SlackActivityJob)
        expect { post "/admin/second_factor", params: { otp: totp_code(credential) } }
          .to slack("with password + authenticator")
      end

      it "tells #alerts when a recovery code was used" do
        create(:totp_credential, :confirmed, user: admin)
        recovery = RecoveryCode.regenerate!(admin).first
        sign_in_with_password

        expect { post "/admin/second_factor", params: { otp: recovery } }
          .to slack("with password + recovery code").and slack("with a recovery code (9 left)", "alerts")
      end

      it "announces the sign-in that sets up an authenticator" do
        sign_in_with_password
        get "/admin/authenticator/new"
        credential = TotpCredential.find_by!(user: admin)

        expect { post "/admin/authenticator", params: { otp: totp_code(credential) } }
          .to slack("with password + new authenticator")
      end

      it "tells #alerts once when an authenticator locks" do
        allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
        create(:totp_credential, :confirmed, user: admin)
        sign_in_with_password
        9.times { post "/admin/second_factor", params: { otp: "000000" } }

        expect { post "/admin/second_factor", params: { otp: "000000" } }
          .to slack("authenticator is locked", "alerts")
        # (The 11th attempt may also trip the rate limit, which says so separately.)
        expect { post "/admin/second_factor", params: { otp: "000000" } }
          .not_to slack("authenticator is locked", "alerts")
      end
    end
  end

  describe "reviews" do
    let(:owner) { create(:user, name: "Owner") }

    it "announces a subscription request" do
      plan = create(:subscription_plan, name: "Gold")

      expect {
        post "/api/v1/subscriptions", headers: auth_headers(owner), as: :json, params: {
          subscription: { subscription_plan_id: plan.id, payment_method: "vodafone_cash",
                          transaction_reference: "VF-1", payer_phone: "01011112222" }
        }
      }.to slack("💳 *Owner*").and slack("requested *Gold*, paid by Vodafone cash")
    end

    it "announces approving and rejecting a subscription" do
      approve = create(:subscription, user: owner)
      patch "/api/v1/admin/subscriptions/#{approve.id}/approve", headers: auth_headers(admin)
      expect(SlackActivityJob).to have_been_enqueued.with(a_string_including("✅", "approved the subscription"), "activity")

      reject = create(:subscription, user: create(:user))
      expect {
        patch "/api/v1/admin/subscriptions/#{reject.id}/reject", params: { reason: "No transfer found" }, headers: auth_headers(admin), as: :json
      }.to slack("rejected the subscription").and slack("No transfer found")
    end

    it "announces a firm submitted for review and its approval" do
      firm = create(:firm, :pending, owner:, name: "Bakery")

      Submissions::NotifyReviewers.call(record: firm, kind: :firm_submitted, screen: "firm", author: owner, name: firm.name)
      expect(SlackActivityJob).to have_been_enqueued.with(a_string_including("submitted the firm *Bakery* for review"), "activity")

      sign_in_admin
      expect { patch "/admin/firms/#{firm.id}/approve" }.to slack("approved the firm *Bakery* (*Owner*")
    end

    it "announces an article rejection with its reason" do
      article = create(:article, :pending, author: owner, title: "News", published_at: nil)
      sign_in_admin

      expect { patch "/admin/articles/#{article.id}/reject", params: { reason: "Off topic" } }
        .to slack("❌").and slack("rejected the article *News*").and slack("Off topic")
    end
  end

  it "announces a deleted account by role only" do
    user = create(:user, password: "password123")

    expect { delete "/api/v1/me", params: { password: "password123" }, headers: auth_headers(user), as: :json }
      .to slack("🗑️ A user account was deleted by its owner")
  end

  it "enqueues nothing for a channel without its webhook", reviewer_mfa: "off" do
    allow(SlackActivity).to receive(:webhook_url).and_return(nil)

    expect { sign_in_with_password }.not_to have_enqueued_job(SlackActivityJob)
  end
end
