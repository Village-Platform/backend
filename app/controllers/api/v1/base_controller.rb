module Api
  module V1
    class BaseController < ApplicationController
      # A user or guest token on every call; the few actions that must work without one skip it.
      before_action :require_api_token!

      private

      # The caller as the feature flags see it: user, app version and platform (FeatureFlags::Context).
      def feature_context
        @feature_context ||= FeatureFlags::Context.from_request(request, current_user)
      end

      def real_estate_enabled?
        RealEstate.supported?(feature_context)
      end
    end
  end
end
