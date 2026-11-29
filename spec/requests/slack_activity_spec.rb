require "rails_helper"

# Sign-ups and completed sign-ins enqueue one SlackActivityJob each (#activity); failures do not.
RSpec.describe "Slack activity messages", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:user, :super_admin, password: "password123") }

  before { allow(SlackActivity).to receive(:webhook_url).and_return("https://hooks.slack.com/services/T0/B0/x") }

  def sign_in_with_password(user = admin)
    post "/admin/login", params: { phone: user.phone, password: "password123" }
  end

  describe "the API" do
    it "announces a registration" do
      expect {
        post "/api/v1/auth/register", params: { user: { name: "Mona", phone: "01012345678", password: "password123" } }, as: :json
      }.to have_enqueued_job(SlackActivityJob).with("registered", kind_of(Integer), "api", nil)

      expect(enqueued_jobs.last[:args].second).to eq(User.find_by!(phone: "01012345678").id)
    end

    it "says nothing about a registration that fails validation" do
      expect {
        post "/api/v1/auth/register", params: { user: { name: "", phone: "1", password: "x" } }, as: :json
      }.not_to have_enqueued_job(SlackActivityJob)
    end

    it "announces a sign-in, and not a wrong password" do
      user = create(:user, password: "password123")

      expect {
        post "/api/v1/auth/login", params: { phone: user.phone, password: "password123" }, as: :json
      }.to have_enqueued_job(SlackActivityJob).with("signed_in", user.id, "api", "success")

      expect {
        post "/api/v1/auth/login", params: { phone: user.phone, password: "wrong-pass" }, as: :json
      }.not_to have_enqueued_job(SlackActivityJob)
    end
  end

  describe "the dashboard" do
    it "announces a password sign-in", reviewer_mfa: "off" do
      expect { sign_in_with_password }
        .to have_enqueued_job(SlackActivityJob).with("signed_in", admin.id, "admin", "success")
    end

    context "with two-factor", reviewer_mfa: "required" do
      it "waits for the code, then announces the sign-in" do
        credential = create(:totp_credential, :confirmed, user: admin)

        expect { sign_in_with_password }.not_to have_enqueued_job(SlackActivityJob)
        expect { post "/admin/second_factor", params: { otp: "000000" } }.not_to have_enqueued_job(SlackActivityJob)
        expect { post "/admin/second_factor", params: { otp: totp_code(credential) } }
          .to have_enqueued_job(SlackActivityJob).with("signed_in", admin.id, "admin", "mfa_success")
      end

      it "says when a recovery code was used" do
        create(:totp_credential, :confirmed, user: admin)
        recovery = RecoveryCode.regenerate!(admin).first
        sign_in_with_password

        expect { post "/admin/second_factor", params: { otp: recovery } }
          .to have_enqueued_job(SlackActivityJob).with("signed_in", admin.id, "admin", "recovery_code_used")
      end

      it "announces the sign-in that sets up an authenticator" do
        sign_in_with_password
        get "/admin/authenticator/new"
        credential = TotpCredential.find_by!(user: admin)

        expect { post "/admin/authenticator", params: { otp: totp_code(credential) } }
          .to have_enqueued_job(SlackActivityJob).with("signed_in", admin.id, "admin", "mfa_enrolled")
      end
    end
  end

  it "enqueues nothing without SLACK_ACTIVITY_WEBHOOK_URL", reviewer_mfa: "off" do
    allow(SlackActivity).to receive(:webhook_url).and_return(nil)

    expect { sign_in_with_password }.not_to have_enqueued_job(SlackActivityJob)
  end
end
