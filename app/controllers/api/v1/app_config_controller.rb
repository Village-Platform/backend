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
      # Public and the same for every caller. Cached for 5 minutes, so a toggle reaches the apps
      # within that time without a request per screen.
      def show
        expires_in 5.minutes, public: true
        render json: { data: { features: FeatureFlag.to_h, **AppSetting.app_config,
                                     dorfsys_api_url: Rails.configuration.x.dorfsys_api_url } }
      end
    end
  end
end
