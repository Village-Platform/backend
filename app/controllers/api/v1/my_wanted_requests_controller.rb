module Api
  module V1
    # The signed-in user's own wanted requests, in every status.
    class MyWantedRequestsController < BaseController
      before_action :authenticate_user!

      def index
        scope = current_user.wanted_requests.includes(*WantedRequest::SERIALIZER_INCLUDES).latest_first
        if params[:status].present?
          statuses = params[:status].to_s.split(",").map(&:strip)
          raise ActionController::ParameterMissing, :status unless statuses.all? { WantedRequest.statuses.key?(_1) }

          scope = scope.where(status: statuses)
        end
        records, meta = paginate(scope)
        render_collection(records, meta, WantedRequestSerializer, user: current_user)
      end

      # POST /me/wanted_requests/:id/close: found it, or no longer looking. Final.
      def close
        request = current_user.wanted_requests.find(params[:id])
        authorize request, :close?
        WantedRequests::Close.call(request:)
        render_record(request, WantedRequestSerializer, user: current_user)
      end
    end
  end
end
