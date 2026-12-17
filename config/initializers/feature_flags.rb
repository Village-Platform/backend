# Parse config/feature_flags.yml at boot (and on each code reload in development), so a malformed
# rule stops the app from starting instead of turning a feature off for everyone.
Rails.application.config.to_prepare do
  FeatureFlags.rollout = nil
  FeatureFlags.rollout
end
