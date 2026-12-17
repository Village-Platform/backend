module FeatureFlags
  # The caller, as the rollout rules see it. The user comes from the token, so it can be trusted.
  # The app version and platform come from headers the client sets (X-App-Version, X-Platform), or
  # else from the device's last registration (PUT /devices, found by X-Installation-Id): use them
  # for compatibility, never to keep someone out.
  class Context
    VERSION_FORMAT = /\A\d+(\.\d+){0,3}\z/

    def self.from_request(request, user)
      new(user:, app_version: request.headers["X-App-Version"], platform: request.headers["X-Platform"],
          installation_id: request.headers["X-Installation-Id"])
    end

    # "10.0.2" and "10.0.2-dev" -> Gem::Version 10.0.2; anything else -> nil.
    def self.parse_version(raw)
      text = raw.to_s.strip.sub(/[-+].*\z/, "")
      Gem::Version.new(text) if text.match?(VERSION_FORMAT)
    end

    attr_reader :user

    def initialize(user: nil, app_version: nil, platform: nil, installation_id: nil)
      @user = user
      @sent_version = app_version.presence
      @sent_platform = platform.presence
      @installation_id = installation_id.presence
    end

    def app_version
      return @app_version if defined?(@app_version)

      @app_version = self.class.parse_version(@sent_version || device&.app_version)
    end

    def platform
      return @platform if defined?(@platform)

      @platform = (@sent_platform || device&.platform)&.downcase
    end

    private

    # Read only when a rule asks for the version or platform and the headers didn't carry it.
    def device
      return @device if defined?(@device)

      @device = @installation_id && Device.find_by(installation_id: @installation_id)
    end
  end
end
