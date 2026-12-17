require "rails_helper"

RSpec.describe AppSetting do
  it "only accepts the known keys" do
    expect(described_class.new(key: "anything", value: "x")).not_to be_valid
    expect(described_class.new(key: "support_instapay", value: "aghour@instapay")).to be_valid
  end

  it "stores phones in their local spelling and rejects what is not an Egyptian mobile" do
    setting = described_class.create!(key: "contact_whatsapp", value: "+20 10 1234 5678")
    expect(setting.value).to eq("01012345678")

    expect(described_class.new(key: "support_vodafone_cash", value: "12345")).not_to be_valid
  end

  it "accepts only https links and positive whole version codes" do
    expect(described_class.new(key: "contact_facebook_url", value: "http://facebook.com/x")).not_to be_valid
    expect(described_class.new(key: "contact_facebook_url", value: "https://facebook.com/x")).to be_valid
    expect(described_class.new(key: "android_min_version_code", value: "56a")).not_to be_valid
    expect(described_class.new(key: "android_min_version_code", value: "57")).to be_valid
  end

  describe ".update_all_from" do
    it "saves the submitted values and deletes the blanked ones" do
      described_class.create!(key: "support_message", value: "قديم")

      invalid = described_class.update_all_from("support_instapay" => " aghour@instapay ", "support_message" => "")

      expect(invalid).to be_empty
      expect(described_class.to_h).to include("support_instapay" => "aghour@instapay", "support_message" => nil)
    end

    it "saves nothing when one value is invalid" do
      invalid = described_class.update_all_from("support_instapay" => "aghour@instapay", "contact_whatsapp" => "123")

      expect(invalid.map(&:key)).to eq([ "contact_whatsapp" ])
      expect(described_class.count).to eq(0)
    end

    it "ignores keys it does not know" do
      expect(described_class.update_all_from("plans" => "on")).to be_empty
      expect(described_class.count).to eq(0)
    end
  end
end
