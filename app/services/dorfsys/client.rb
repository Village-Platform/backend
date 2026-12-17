module Dorfsys
  # The adapter between the app and the DorfSys partner API: callers see these methods, plain hashes
  # with string keys (the contract's JSON) and the Dorfsys::* errors only.
  #
  # DORFSYS_API_URL is the API's base (https://api.dorfsys.com); every route is under /partner/v1.
  # DORFSYS_PARTNER_KEY is our partner key. Without both, the client is off: no restaurant is
  # listed and no menu found, so nothing can be ordered (fails closed, like FCM without a key).
  #
  # Timeouts are short on purpose: the firm list and the menu must never wait long on DorfSys.
  class Client
    OPEN_TIMEOUT = 2
    READ_TIMEOUT = 3

    NETWORK_ERRORS = [ Net::OpenTimeout, Net::ReadTimeout, SocketError, IOError, EOFError,
                       Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH, Errno::ETIMEDOUT,
                       OpenSSL::SSL::SSLError ].freeze

    def initialize(base_url: ENV["DORFSYS_API_URL"].presence, partner_key: ENV["DORFSYS_PARTNER_KEY"].presence)
      @base_url = base_url&.chomp("/")
      @partner_key = partner_key
    end

    def enabled?
      @base_url.present? && @partner_key.present?
    end

    # GET /partner/v1/restaurants: every restaurant opted in to Aghour, open or not.
    def restaurants
      return disabled("restaurants", []) unless enabled?

      body = parse(checked(get("/restaurants")))
      body.fetch("data") { raise Unavailable, "DorfSys restaurants: no data in the answer" }
    end

    # GET /partner/v1/restaurants/{slug}/menu. Pass the etag of the menu we hold to get
    # Menu.not_modified back instead of the whole menu when it hasn't changed.
    def menu(slug, etag: nil)
      raise disabled("menu", NotFound.new("DorfSys is not configured", status: 404)) unless enabled?

      headers = etag ? { "If-None-Match" => etag } : {}
      response = get("/restaurants/#{ERB::Util.url_encode(slug)}/menu", headers)
      return Menu.not_modified(response["ETag"] || etag) if response.code.to_i == 304

      body = parse(checked(response))
      Menu.new(data: body.fetch("data") { raise Unavailable, "DorfSys menu: no data in the answer" }, etag: response["ETag"])
    end

    private

    def get(path, headers = {})
      perform(Net::HTTP::Get.new(uri(path), default_headers.merge(headers)))
    end

    def perform(request)
      uri = request.uri
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                      open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT) { |http| http.request(request) }
    rescue *NETWORK_ERRORS => e
      raise Unavailable, "DorfSys unreachable: #{e.class}: #{e.message}"
    end

    def uri(path) = URI("#{@base_url}/partner/v1#{path}")

    def default_headers
      {
        "Authorization" => "Bearer #{@partner_key}",
        "Accept" => "application/json",
        "Accept-Language" => "ar",
        "User-Agent" => "village-platform"
      }
    end

    # Returns the response when it is a 2xx, otherwise raises the matching Dorfsys::* error.
    def checked(response)
      status = response.code.to_i
      return response if status.between?(200, 299)

      raise error_for(status, response)
    end

    def error_for(status, response)
      error = parse_error(response.body)
      code = error["code"].presence
      message = error["message"].presence || "DorfSys #{status}#{" #{code}" if code}"
      options = { status:, code:, details: error["details"] }

      case status
      when 401, 403 then AuthError.new(message, **options)
      when 404 then NotFound.new(message, **options)
      when 429 then RateLimited.new(message, retry_after: Integer(response["Retry-After"].to_s, exception: false), **options)
      when 400..499 then Refused.new(message, **options)
      else Unavailable.new(message, **options)
      end
    end

    def parse(response)
      body = JSON.parse(response.body.to_s)
      raise Unavailable, "DorfSys answered JSON that isn't an object" unless body.is_a?(Hash)

      body
    rescue JSON::ParserError => e
      raise Unavailable, "DorfSys answered something that isn't JSON: #{e.message}"
    end

    # { "error": { "code", "message", "details" } }, or {} for a body that isn't that.
    def parse_error(body)
      error = JSON.parse(body.to_s)["error"]
      error.is_a?(Hash) ? error : {}
    rescue JSON::ParserError, TypeError
      {}
    end

    def disabled(action, result)
      Rails.logger.info("[Dorfsys] #{action} skipped: DORFSYS_API_URL / DORFSYS_PARTNER_KEY not set")
      result
    end
  end
end
