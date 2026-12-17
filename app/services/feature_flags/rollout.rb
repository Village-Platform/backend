module FeatureFlags
  # The rules of config/feature_flags.yml, by flag. Anything malformed raises ArgumentError while
  # parsing, which happens at boot, so a typo fails the deploy instead of turning a feature off.
  class Rollout
    SECTIONS = %w[ description rules ].freeze

    def initialize(definitions)
      @rules = (definitions || {}).to_h.to_h do |key, definition|
        key = key.to_s
        [ key, parse(key, definition) ]
      end
    end

    def keys
      @rules.keys
    end

    # A flag with rules: on when any rule matches. A flag without: nothing to check here.
    def allows?(key, context)
      rules = @rules[key.to_s]
      rules.nil? || rules.any? { |rule| rule.match?(context) }
    end

    private

    def parse(key, definition)
      where = "config/feature_flags.yml: #{key}"
      raise ArgumentError, "#{where}: not a flag key (lowercase letters, digits and _)" unless key.match?(FeatureFlag::KEY_FORMAT)
      raise ArgumentError, "#{where}: expected description and rules" unless definition.is_a?(Hash)

      definition = definition.deep_stringify_keys
      unknown = definition.keys - SECTIONS
      raise ArgumentError, "#{where}: unknown #{unknown.join(', ')} (expected #{SECTIONS.join(' and ')})" if unknown.any?

      rules = definition["rules"]
      raise ArgumentError, "#{where}: rules must be a list (an empty list is off for everyone)" unless rules.is_a?(Array)

      rules.each_with_index.map { |conditions, index| Rule.new(key, conditions, "#{where}.rules[#{index}]") }
    end
  end
end
