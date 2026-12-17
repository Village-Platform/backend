module Api
  module V1
    # Order events DorfSys posts us (docs/food-ordering.md, "Status updates"). DorfSys holds no
    # token of ours: the request is trusted by its signature alone (DorfsysWebhook).
    class DorfsysEventsController < BaseController
      skip_before_action :require_api_token!

      # POST /api/v1/dorfsys/events -> 200 for every event we accept, known or not, seen or not.
      def create
        body = request.raw_post
        return render_error(:unauthorized, "unauthorized") unless DorfsysWebhook.verified?(request.headers[DorfsysWebhook::HEADER], body)

        FoodOrders::StatusEvent.call(JSON.parse(body))
        head :ok
      rescue JSON::ParserError, FoodOrders::StatusEvent::Invalid
        render_error(:bad_request, "bad_request")
      end
    end
  end
end
