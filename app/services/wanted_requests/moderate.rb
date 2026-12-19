module WantedRequests
  # A super admin's change to a wanted request's status from the dashboard, without the
  # requester's limits or a notification.
  #
  # republish: active, expired or closed -> active for MarketSettings.wanted_request_days from now.
  # close:     pending or active -> closed.
  module Moderate
    module_function

    def republish(request)
      change(request, %w[ active expired closed ]) do
        request.update!(status: :active, expires_at: MarketSettings.wanted_request_duration.from_now, closed_at: nil)
      end
    end

    def close(request)
      change(request, %w[ pending active ]) { request.update!(status: :closed, closed_at: Time.current) }
    end

    def change(request, from)
      request.with_lock do
        raise Listings::StateError, "wanted_request_status" unless from.include?(request.status)

        yield
      end
      request
    end
    private_class_method :change
  end
end
