module Submissions
  # A create refused before it reaches the database. `code` is the API error code
  # (errors.api.<code>): subscription_required for the firm quota, too_many_pending for the cap on
  # submissions waiting for review.
  # `interpolations` fill the message's %{...} placeholders.
  class LimitError < StandardError
    attr_reader :code, :interpolations

    def initialize(code, **interpolations)
      @code = code
      @interpolations = interpolations
      super("Submission refused: #{code}")
    end
  end
end
