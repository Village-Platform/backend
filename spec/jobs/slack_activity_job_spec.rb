require "rails_helper"

RSpec.describe SlackActivityJob do
  let(:user) { create(:user, :super_admin, name: "Ahmed <!channel>", phone: "01012345678") }

  before { allow(SlackActivity).to receive(:webhook_url).and_return("https://hooks.slack.com/services/T0/B0/x") }

  it "posts the sign-in with name, role, the phone's last four digits and how" do
    expect(SlackActivity).to receive(:post)
      .with("🔑 *Ahmed &lt;!channel&gt;* (super_admin, ****5678) signed in to the dashboard with password + recovery code ⚠️")

    described_class.perform_now("signed_in", user.id, "admin", "recovery_code_used")
  end

  it "posts a registration" do
    expect(SlackActivity).to receive(:post).with(/\A🆕 New account: \*Ahmed .*\* \(super_admin, \*\*\*\*5678\) registered in the app\z/)

    described_class.perform_now("registered", user.id, "api", nil)
  end

  it "skips a user that no longer exists" do
    expect(SlackActivity).not_to receive(:post)

    described_class.perform_now("signed_in", 0, "api", "success")
  end

  it "skips everything once the webhook is unset" do
    allow(SlackActivity).to receive(:webhook_url).and_return(nil)
    expect(SlackActivity).not_to receive(:post)

    described_class.perform_now("signed_in", user.id, "api", "success")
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
end
