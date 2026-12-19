# Which app features a caller gets, from the FeatureFlag rows edited at /admin/feature_flags.
# A flag is on for a caller when its switch is on AND the caller is in its audience: everyone
# ("for_everyone", guests included) or a signed-in user whose phone is in the flag's list.
#
# GET /api/v1/app_config sends .resolve(context) to the apps; an endpoint a feature needs checks
# .enabled? itself, because hiding a screen in the app keeps no one out.
module FeatureFlags
  class << self
    # { "food_ordering" => true, ... } for this caller: every flag that has a row or a default.
    def resolve(context)
      flags = FeatureFlag.all.index_by(&:key)
      FeatureFlag::DEFAULTS.keys.union(flags.keys).index_with { |key| flags[key]&.on_for?(context) || false }
    end

    def enabled?(key, context)
      FeatureFlag.find_by(key: key.to_s)&.on_for?(context) || false
    end
  end
end
