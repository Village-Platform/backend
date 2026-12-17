# Which app features a caller gets. Two layers, and both must say yes:
#
#   1. The switch at /admin/feature_flags (FeatureFlag rows): the master switch. Instant, no deploy.
#   2. The rollout rules in config/feature_flags.yml (FeatureFlags::Rollout): who gets it. Changed by a
#      reviewed commit and a deploy. A flag with no rules there is on for everyone once switched on.
#
# GET /api/v1/app_config sends .resolve(context) to the apps; an endpoint a feature needs checks
# .enabled? itself, because hiding a screen in the app keeps no one out.
module FeatureFlags
  class << self
    # { "food_ordering" => true, ... } for this caller: every flag that has a switch or rules.
    def resolve(context)
      switches = FeatureFlag.to_h
      (switches.keys | rollout.keys).index_with do |key|
        switches.fetch(key, false) && rollout.allows?(key, context)
      end
    end

    def enabled?(key, context)
      FeatureFlag.enabled?(key) && rollout.allows?(key, context)
    end

    # The rules from config/feature_flags.yml, parsed once (config/initializers/feature_flags.rb).
    def rollout
      @rollout ||= Rollout.new(Rails.configuration.x.feature_flags)
    end

    # Specs swap the rules in; nil goes back to config/feature_flags.yml.
    attr_writer :rollout
  end
end
