module FeatureFlagHelpers
  # Runs the block with these rollout rules instead of config/feature_flags.yml.
  def with_feature_rules(definitions)
    FeatureFlags.rollout = FeatureFlags::Rollout.new(definitions)
    yield
  ensure
    FeatureFlags.rollout = nil
  end
end

RSpec.configure { |config| config.include FeatureFlagHelpers }
