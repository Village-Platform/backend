require "rails_helper"

RSpec.describe FeatureFlags do
  let(:user) { create(:user) }

  def context(user: nil, **rest) = FeatureFlags::Context.new(user:, **rest)

  describe ".resolve" do
    it "needs the switch, and then everyone or a listed phone" do
      create(:feature_flag, key: "beta", enabled: true, allowed_phones: user.phone)

      expect(described_class.resolve(context(user:))).to include("beta" => true)
      expect(described_class.resolve(context(user: create(:user)))).to include("beta" => false)
      expect(described_class.resolve(context)).to include("beta" => false) # a guest
    end

    it "turns a flag on for everyone, guests included, with the checkbox" do
      create(:feature_flag, key: "beta", enabled: true, for_everyone: true)

      expect(described_class.resolve(context)).to include("beta" => true)
      expect(described_class.resolve(context(user:))).to include("beta" => true)
    end

    it "keeps a flag off for everyone while its switch is off, whatever the audience" do
      create(:feature_flag, key: "beta", enabled: false, for_everyone: true, allowed_phones: user.phone)

      expect(described_class.resolve(context(user:))).to include("beta" => false)
      expect(described_class.enabled?(:beta, context(user:))).to be(false)
    end

    it "reports the built-in flags as off without a row, and unknown keys as off" do
      expect(described_class.resolve(context)).to include("food_browsing" => false, "food_ordering" => false)
      expect(described_class.enabled?(:nothing, context)).to be(false)
    end

    it "matches a phone in any spelling the list and the account use" do
      user = create(:user, phone: "+201012345678")
      create(:feature_flag, key: "beta", enabled: true, allowed_phones: "0020 10 1234 5678\n01099999999")

      expect(described_class.enabled?(:beta, context(user:))).to be(true)
    end
  end

  describe "percent" do
    it "keeps a user in the bucket as it grows, and leaves guests out" do
      users = create_list(:user, 40)
      in_at = lambda do |percent|
        flag = build(:feature_flag, key: "beta", enabled: true, percent:)
        users.select { |u| flag.on_for?(context(user: u)) }
      end

      expect(in_at.call(0)).to be_empty
      expect(in_at.call(100)).to match_array(users)
      expect(in_at.call(30) - in_at.call(60)).to be_empty
      expect(build(:feature_flag, enabled: true, percent: 100).on_for?(context)).to be(false)
    end
  end

  describe "limits" do
    it "needs the minimum version, counting a dev build as its release and a missing version as no match" do
      flag = build(:feature_flag, enabled: true, for_everyone: true, min_app_version: "10.1.0")

      expect(flag.on_for?(context(app_version: "10.1.0-dev"))).to be(true)
      expect(flag.on_for?(context(app_version: "10.10.0"))).to be(true)
      expect(flag.on_for?(context(app_version: "10.0.2"))).to be(false)
      expect(flag.on_for?(context(app_version: "garbage"))).to be(false)
      expect(flag.on_for?(context)).to be(false)
    end

    it "limits the platforms for everyone in the audience, and falls back to the registered device" do
      create(:device, installation_id: "phone-a", app_version: "10.2.0", platform: "android")
      flag = build(:feature_flag, enabled: true, for_everyone: true, min_app_version: "10.1.0", platforms: [ "android" ])

      expect(flag.on_for?(context(installation_id: "phone-a"))).to be(true)
      expect(flag.on_for?(context(installation_id: "phone-a", platform: "ios"))).to be(false)
      expect(flag.on_for?(context(installation_id: "unknown"))).to be(false)
    end

    it "applies the limits to a listed phone too" do
      flag = build(:feature_flag, enabled: true, allowed_phones: user.phone, platforms: [ "ios" ])

      expect(flag.on_for?(context(user:, platform: "android"))).to be(false)
      expect(flag.on_for?(context(user:, platform: "ios"))).to be(true)
    end

    it "refuses bad values" do
      flag = build(:feature_flag, percent: 101, min_app_version: "ten", platforms: [ "windows" ])

      expect(flag).not_to be_valid
      expect(flag.errors.attribute_names).to include(:percent, :min_app_version, :platforms)
    end
  end
end
