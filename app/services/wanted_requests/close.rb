module WantedRequests
  # The requester closes their request (found it, or no longer looking). Final.
  class Close
    def self.call(request:)
      request.with_lock do
        raise Listings::StateError, "wanted_request_not_open" unless request.pending? || request.active?

        request.update!(status: :closed, closed_at: Time.current)
      end
      request
    end
  end
end
