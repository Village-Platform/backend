module WantedRequests
  # A resident's wanted request, always pending review, within WantedRequest::MAX_OPEN open (pending
  # or active) at once (403 wanted_limit_reached). The owner row is locked so two parallel creates
  # cannot both pass the count.
  class Create
    def self.call(owner:, attributes:, specs: nil) = new(owner:, attributes:, specs:).call

    def initialize(owner:, attributes:, specs:)
      @owner = owner
      @attributes = attributes
      @specs = specs
    end

    def call
      request = WantedRequest.transaction do
        @owner.lock!
        if @owner.wanted_requests.where(status: WantedRequest::OPEN_STATUSES).count >= WantedRequest::MAX_OPEN
          raise Submissions::LimitError.new("wanted_limit_reached", count: ArabicText.digits(WantedRequest::MAX_OPEN))
        end

        @owner.wanted_requests.build(@attributes).tap do |request|
          request.attributes_input = @specs if @specs
          request.status = :pending
          request.save!
        end
      end
      SlackActivity.submitted(request, kind: "wanted_request", author: @owner, name: request.title)
      request
    end
  end
end
