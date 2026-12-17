require "rails_helper"

RSpec.describe SlackActivityJob do
  include ActiveJob::TestHelper

  before { allow(SlackActivity).to receive(:webhook_url).and_return("https://hooks.slack.com/services/T0/B0/x") }

  it "posts the text to its channel" do
    expect(SlackActivity).to receive(:post).with("hello", channel: "alerts")

    described_class.perform_now("hello", "alerts")
  end

  it "skips a channel whose webhook is unset" do
    allow(SlackActivity).to receive(:webhook_url).with("alerts").and_return(nil)
    expect(SlackActivity).not_to receive(:post)

    described_class.perform_now("hello", "alerts")
  end

  describe "SlackActivity.post" do
    let(:http) { instance_double(Net::HTTP) }

    before { allow(Net::HTTP).to receive(:start).and_yield(http) }

    it "sends the text as JSON to the webhook" do
      expect(http).to receive(:post)
        .with("/services/T0/B0/x", { text: "hi" }.to_json, "Content-Type" => "application/json")
        .and_return(Net::HTTPOK.new("1.1", "200", "ok"))

      SlackActivity.post("hi")
    end

    it "raises on a non-2xx answer, so the job retries" do
      not_found = Net::HTTPNotFound.new("1.1", "404", "Not Found")
      allow(not_found).to receive(:body).and_return("no_service")
      allow(http).to receive(:post).and_return(not_found)

      expect { SlackActivity.post("hi") }.to raise_error(SlackActivity::DeliveryError, /404/)
    end
  end

  describe "messages" do
    let(:user) { create(:user, :super_admin, name: "Ahmed <!channel>", phone: "01012345678") }

    def enqueued_texts = enqueued_jobs.select { |j| j[:job] == described_class }.map { |j| j[:args] }

    it "escapes names and shows only the phone's last four digits" do
      SlackActivity.signed_in(user, surface: "admin")

      expect(enqueued_texts).to eq([
        [ "🔑 *Ahmed &lt;!channel&gt;* (super_admin, ****5678) signed in to the dashboard with password", "activity" ],
        [ "🔑 *Ahmed &lt;!channel&gt;* (super_admin, ****5678) signed in to the dashboard with password", "dorfsys_activities" ]
      ])
    end

    it "links to the dashboard when APP_URL is set" do
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("APP_URL").and_return("https://aghour.example/")
      firm = create(:firm, :pending, name: "Bakery")

      SlackActivity.submitted(firm, kind: "firm", author: firm.owner, name: firm.name)

      expect(enqueued_texts.last.first).to end_with(" · <https://aghour.example/admin/firms/#{firm.id}|open>")
    end

    it "says a campaign was sent to #activity, and a failed one in #alerts" do
      sent = build_stubbed(:notification_campaign, title: "Eid", status: :sent, recipients_count: 42)
      failed = build_stubbed(:notification_campaign, title: "Eid", status: :failed, last_error: "auth")

      SlackActivity.campaign_finished(sent)
      SlackActivity.campaign_finished(failed)

      expect(enqueued_texts.map(&:last)).to eq(%w[ activity dorfsys_activities alerts ])
      expect(enqueued_texts.first.first).to include("sent to 42 inbox(es)")
      expect(enqueued_texts.last.first).to include("failed: auth")
    end

    it "posts the daily marketplace run to both activity channels" do
      SlackActivity.listings_expired(expired: 3, reminded: 1)

      expect(enqueued_texts).to eq([
        [ "🛒 Daily marketplace run: 3 listing(s) expired, 1 expiry reminder(s) sent", "activity" ],
        [ "🛒 Daily marketplace run: 3 listing(s) expired, 1 expiry reminder(s) sent", "dorfsys_activities" ]
      ])
    end

    it "keeps alerts out of #dorfsys-activities" do
      SlackActivity.say("🚨 test", channel: "alerts")

      expect(enqueued_texts).to eq([ [ "🚨 test", "alerts" ] ])
    end

    it "posts to #dorfsys-activities only when its own webhook is set" do
      allow(SlackActivity).to receive(:webhook_url).with("activity").and_return("https://hooks.slack.com/services/T0/B0/a")
      allow(SlackActivity).to receive(:webhook_url).with("dorfsys_activities").and_return(nil)

      SlackActivity.listings_expired(expired: 1, reminded: 0)

      expect(enqueued_texts).to eq([ [ "🛒 Daily marketplace run: 1 listing(s) expired, 0 expiry reminder(s) sent", "activity" ] ])
    end

    it "says a burst of rate-limited logins once per window" do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)

      3.times { SlackActivity.admin_rate_limited("login", "0101 234 5678") }

      expect(enqueued_texts).to eq([ [ "🚫 Dashboard login rate-limited for ****5678. Someone may be guessing.", "alerts" ] ])
    end

    it "never raises, even when enqueueing fails" do
      allow(SlackActivityJob).to receive(:perform_later).and_raise(ActiveRecord::ConnectionNotEstablished)

      expect { SlackActivity.account_deleted("user") }.not_to raise_error
    end
  end
end
