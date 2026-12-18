require "rails_helper"

RSpec.describe FeatureFlags do
  let(:user) { create(:user) }

  def context(user: nil, **headers)
    FeatureFlags::Context.new(user:, **headers)
  end

  def rollout(rules)
    FeatureFlags::Rollout.new("beta" => { "rules" => rules })
  end

  describe FeatureFlags::Rollout do
    it "parses the shipped config/feature_flags.yml" do
      expect { described_class.new(Rails.configuration.x.feature_flags) }.not_to raise_error
      expect(described_class.new(Rails.configuration.x.feature_flags).keys).to include("food_ordering")
    end

    it "has a staging section that opens ordering to every signed-in user, leaving production's rules alone" do
      production = described_class.new(Rails.application.config_for(:feature_flags, env: "production"))
      staging = described_class.new(Rails.application.config_for(:feature_flags, env: "staging"))

      expect(production.allows?("food_ordering", context(user:))).to be(false)
      expect(staging.allows?("food_ordering", context(user:))).to be(true)
      expect(staging.allows?("food_browsing", context)).to be(true)
    end

    it "turns a flag on when any rule matches, and needs every condition of that rule" do
      other = create(:user)
      flags = rollout([ { "user_ids" => [ user.id ] }, { "user_ids" => [ other.id ], "min_app_version" => "10.1.0" } ])

      expect(flags.allows?("beta", context(user:))).to be(true)
      expect(flags.allows?("beta", context(user: other, app_version: "10.0.9"))).to be(false)
      expect(flags.allows?("beta", context(user: other, app_version: "10.1.0"))).to be(true)
    end

    it "is off for everyone with an empty rule list, and leaves a flag without rules to its switch" do
      flags = rollout([])

      expect(flags.allows?("beta", context(user:))).to be(false)
      expect(flags.allows?("not_listed", context)).to be(true)
    end

    it "matches user_ids only for those signed-in users" do
      flags = rollout([ { "user_ids" => [ user.id ] } ])

      expect(flags.allows?("beta", context(user: create(:user)))).to be(false)
      expect(flags.allows?("beta", context)).to be(false)
    end

    it "keeps a user in the percent bucket as it grows, and leaves guests out" do
      users = create_list(:user, 40)
      in_at = ->(percent) { users.select { |u| rollout([ { "percent" => percent } ]).allows?("beta", context(user: u)) } }

      expect(in_at.call(0)).to be_empty
      expect(in_at.call(100)).to match_array(users)
      expect(in_at.call(30) - in_at.call(60)).to be_empty
      expect(rollout([ { "percent" => 100 } ]).allows?("beta", context)).to be(false)
    end

    it "compares the app version, counting a dev build as its release and a missing version as no match" do
      flags = rollout([ { "min_app_version" => "10.1.0" } ])

      expect(flags.allows?("beta", context(app_version: "10.1.0-dev"))).to be(true)
      expect(flags.allows?("beta", context(app_version: "10.10.0"))).to be(true)
      expect(flags.allows?("beta", context(app_version: "10.0.2"))).to be(false)
      expect(flags.allows?("beta", context(app_version: "garbage"))).to be(false)
      expect(flags.allows?("beta", context)).to be(false)
    end

    it "falls back to the device's registered version and platform when the headers carry none" do
      create(:device, installation_id: "phone-a", app_version: "10.2.0", platform: "android")
      flags = rollout([ { "min_app_version" => "10.1.0", "platforms" => [ "android" ] } ])

      expect(flags.allows?("beta", context(installation_id: "phone-a"))).to be(true)
      expect(flags.allows?("beta", context(installation_id: "phone-a", platform: "ios"))).to be(false)
      expect(flags.allows?("beta", context(installation_id: "unknown"))).to be(false)
    end

    it "matches everyone, guests included" do
      expect(rollout([ { "everyone" => true } ]).allows?("beta", context)).to be(true)
    end

    {
      "an unknown condition" => [ { "user_id" => [ 1 ] } ],
      "an empty rule" => [ {} ],
      "user ids that aren't numbers" => [ { "user_ids" => [ "01012345678" ] } ],
      "a percent over 100" => [ { "percent" => 101 } ],
      "an unquoted version" => [ { "min_app_version" => 10.1 } ],
      "an unknown platform" => [ { "platforms" => [ "windows" ] } ],
      "everyone: false" => [ { "everyone" => false } ]
    }.each do |problem, rules|
      it "refuses #{problem}" do
        expect { rollout(rules) }.to raise_error(ArgumentError, /config\/feature_flags.yml: beta/)
      end
    end

    it "refuses a flag without a rule list or with a bad key" do
      expect { described_class.new("beta" => { "description" => "x" }) }.to raise_error(ArgumentError, /rules must be a list/)
      expect { described_class.new("Beta" => { "rules" => [] }) }.to raise_error(ArgumentError, /not a flag key/)
      expect { described_class.new("beta" => { "rules" => [], "owner" => "me" }) }.to raise_error(ArgumentError, /unknown owner/)
    end
  end

  describe ".resolve" do
    it "needs both the dashboard switch and a matching rule" do
      with_feature_rules("food_ordering" => { "rules" => [ { "user_ids" => [ user.id ] } ] }) do
        expect(described_class.resolve(context(user:))).to include("food_ordering" => false)

        create(:feature_flag, key: "food_ordering", enabled: true)
        expect(described_class.resolve(context(user:))).to include("food_ordering" => true)
        expect(described_class.resolve(context(user: create(:user)))).to include("food_ordering" => false)
      end
    end

    it "keeps flags without rules on the switch alone, and lists flags that only have rules" do
      create(:feature_flag, key: "reviews", enabled: true)

      with_feature_rules("new_thing" => { "rules" => [ { "everyone" => true } ] }) do
        expect(described_class.resolve(context)).to include("reviews" => true, "new_thing" => false)
        expect(described_class.enabled?(:reviews, context)).to be(true)
      end
    end
  end
end
