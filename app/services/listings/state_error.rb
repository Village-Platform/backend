module Listings
  # An action the listing's status does not allow (sold when not active, renew when not expired,
  # editing a sold one). `code` is the API error code (errors.api.<code>).
  class StateError < StandardError
    attr_reader :code

    def initialize(code)
      @code = code
      super("Listing action refused: #{code}")
    end
  end
end
