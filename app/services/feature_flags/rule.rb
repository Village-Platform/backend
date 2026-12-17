require "zlib"

module FeatureFlags
  # One rule of a flag: every condition in it must hold. A condition that needs something the caller
  # didn't give (a signed-in user, an app version) doesn't match, so features fail closed.
  class Rule
    CONDITIONS = %w[ user_ids percent min_app_version platforms everyone ].freeze

    def initialize(flag, conditions, where)
      raise ArgumentError, "#{where}: a rule is a map of conditions" unless conditions.is_a?(Hash)

      conditions = conditions.stringify_keys
      raise ArgumentError, "#{where}: empty rule (use everyone: true)" if conditions.empty?

      unknown = conditions.keys - CONDITIONS
      raise ArgumentError, "#{where}: unknown #{unknown.join(', ')} (known: #{CONDITIONS.join(', ')})" if unknown.any?

      @flag = flag
      @checks = conditions.map { |name, value| send(:"#{name}_check", value, "#{where}.#{name}") }
    end

    def match?(context)
      @checks.all? { |check| check.call(context) }
    end

    private

    def user_ids_check(value, where)
      raise ArgumentError, "#{where}: a list of user ids" unless value.is_a?(Array) && value.all?(Integer)

      ids = value.to_set
      ->(context) { context.user.present? && ids.include?(context.user.id) }
    end

    # crc32 of "flag:user_id": the same user always lands in the same bucket, so raising the percent
    # only adds people, and each flag picks a different slice of users.
    def percent_check(value, where)
      raise ArgumentError, "#{where}: a whole number from 0 to 100" unless value.is_a?(Integer) && value.between?(0, 100)

      flag = @flag
      ->(context) { context.user.present? && Zlib.crc32("#{flag}:#{context.user.id}") % 100 < value }
    end

    def min_app_version_check(value, where)
      minimum = Context.parse_version(value) if value.is_a?(String)
      raise ArgumentError, "#{where}: a quoted version such as \"10.1.0\"" unless minimum

      ->(context) { context.app_version.present? && context.app_version >= minimum }
    end

    def platforms_check(value, where)
      valid = value.is_a?(Array) && value.any? && value.all? { |platform| Device::PLATFORMS.include?(platform.to_s) }
      raise ArgumentError, "#{where}: a list from #{Device::PLATFORMS.join(', ')}" unless valid

      platforms = value.map(&:to_s)
      ->(context) { platforms.include?(context.platform) }
    end

    def everyone_check(value, where)
      raise ArgumentError, "#{where}: only true (remove the rule to turn it off)" unless value == true

      ->(_context) { true }
    end
  end
end
