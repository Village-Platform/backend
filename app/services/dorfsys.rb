# The DorfSys partner API (docs/partner-api.md): Aghour orders food from DorfSys restaurants on its
# users' behalf. Everything that talks to DorfSys goes through Dorfsys.client, so specs can swap it
# for FakeDorfsys (spec/support/fake_dorfsys.rb) and nothing in the suite reaches the network.
module Dorfsys
  # Every failure is one of these, so callers handle Dorfsys::Error and nothing from Net::HTTP.
  class Error < StandardError
    attr_reader :status, :code, :details

    def initialize(message = nil, status: nil, code: nil, details: {})
      super(message)
      @status = status
      @code = code
      @details = details || {}
    end
  end

  # An unknown restaurant or order, or one outside our scope (DorfSys never says which).
  class NotFound < Error; end

  # A missing, unknown or revoked partner key. Retrying cannot help.
  class AuthError < Error; end

  # Over a DorfSys limit (429): try again no sooner than retry_after seconds.
  class RateLimited < Error
    attr_reader :retry_after

    def initialize(message = nil, retry_after: nil, **)
      super(message, **)
      @retry_after = retry_after
    end
  end

  # DorfSys can't be reached, timed out, answered 5xx or answered something that isn't the contract.
  # Fail closed: nothing can be ordered, and the firm list stays fast.
  class Unavailable < Error; end

  # DorfSys refused the request for a reason it names (`code`: restaurant_closed, not_accepting,
  # item_unavailable, ...). `message` is plain Arabic, fit to show the customer.
  class Refused < Error; end

  # GET .../menu: the menu, or `not_modified?` when DorfSys answered 304 to the etag we sent.
  Menu = Data.define(:data, :etag) do
    def self.not_modified(etag) = new(data: nil, etag:)

    def not_modified? = data.nil?
  end

  class << self
    attr_writer :client

    def client
      @client ||= Client.new
    end

    def reset!
      @client = nil
    end
  end
end
