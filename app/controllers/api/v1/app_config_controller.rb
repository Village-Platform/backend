module Api
  module V1
    class AppConfigController < BaseController
      # Read before the app holds any token, and the one place an old app can learn it must update.
      skip_before_action :require_api_token!

      # GET /api/v1/app_config ->
      #   { data: { features: { <flag>: true|false },
      #             support: { instapay:, instapay_link:, vodafone_cash:, message: },
      #             contact: { facebook_url:, whatsapp: },
      #             android: { min_version_code: },
      #             dorfsys_api_url: } }
      # Unset values are null; the apps hide what they would show. Phones are digits only.
      # `features` is worked out for the caller (FeatureFlags: the dashboard switch, then everyone, the
      # phone list or a percent, within the version/platform limits), from the token the app already sends. So the answer is cached for 5 minutes on
      # the phone only (private), never by a shared cache, and Vary names what it reads.
      def show
        expires_in 5.minutes
        response.headers["Vary"] = "Authorization, X-App-Version, X-Platform, X-Installation-Id"
        render json: { data: { features: FeatureFlags.resolve(feature_context), **AppSetting.app_config,
                                     dorfsys_api_url: Rails.configuration.x.dorfsys_api_url } }
      end
    end
  end
end
