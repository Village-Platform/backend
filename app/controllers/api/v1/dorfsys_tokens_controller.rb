module Api
  module V1
    # The token the Android app shows DorfSys to order food for the signed-in user
    # (docs/food-ordering.md). Guests browse DorfSys without one, so only signed-in users can order.
    class DorfsysTokensController < BaseController
      before_action :authenticate_user!
      # The app asks once per 15 minutes of ordering; anything near this is a bug or a script.
      rate_limit to: 30, within: 1.minute, only: :create, by: -> { current_user.id },
                 with: -> { render_error(:too_many_requests, "rate_limited") }

      # POST /api/v1/dorfsys/token -> 201 { data: { token:, expires_at: } }
      def create
        return render_error(:service_unavailable, "ordering_unavailable") unless DorfsysToken.configured?

        issued = DorfsysToken.issue(current_user)
        render json: { data: { token: issued.token, expires_at: issued.expires_at.iso8601 } }, status: :created
      end
    end
  end
end
