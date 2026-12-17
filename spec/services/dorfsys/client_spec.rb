require "rails_helper"

# The real client (every other example gets FakeDorfsys), with Net::HTTP stubbed: no network.
RSpec.describe Dorfsys::Client do
  let(:client) { described_class.new(base_url: "https://dorfsys.test/", partner_key: "pk_test") }
  let(:sent) { [] }
  let(:responses) { [] }
  let(:http) { instance_double(Net::HTTP) }

  before do
    allow(Net::HTTP).to receive(:start).and_yield(http)
    allow(http).to receive(:request) do |request|
      sent << request
      responses.shift || respond(200, { data: [] })
    end
  end

  def respond(status, body = nil, headers = {})
    klass = Net::HTTPResponse::CODE_TO_OBJ.fetch(status.to_s)
    klass.new("1.1", status.to_s, "").tap do |response|
      headers.each { |name, value| response[name] = value }
      allow(response).to receive(:body).and_return(body.is_a?(String) || body.nil? ? body : body.to_json)
    end
  end

  def answer(...) = responses << respond(...)

  def dorfsys_error(code, message = "رسالة")
    { error: { code:, message:, details: { items: [ 41 ] } } }
  end

  describe "#restaurants" do
    it "GETs the partner route with the key and returns the data" do
      answer(200, { data: [ { slug: "abu-ali", accepting_orders: true } ] })

      expect(client.restaurants).to eq([ { "slug" => "abu-ali", "accepting_orders" => true } ])

      request = sent.last
      expect(request.uri.to_s).to eq("https://dorfsys.test/partner/v1/restaurants")
      expect(request["Authorization"]).to eq("Bearer pk_test")
      expect(request["Accept-Language"]).to eq("ar")
      expect(Net::HTTP).to have_received(:start)
        .with("dorfsys.test", 443, use_ssl: true, open_timeout: 2, read_timeout: 3)
    end

    it "is off without a key: no request, no restaurants" do
      off = described_class.new(base_url: "https://dorfsys.test", partner_key: nil)

      expect(off).not_to be_enabled
      expect(off.restaurants).to eq([])
      expect(Net::HTTP).not_to have_received(:start)
    end

    it "is off without a URL" do
      expect(described_class.new(base_url: nil, partner_key: "pk_test")).not_to be_enabled
    end
  end

  describe "#menu" do
    it "returns the menu and its etag, with the slug escaped in the path" do
      answer(200, { data: { restaurant_slug: "abu ali", categories: [] } }, "ETag" => '"v1"')

      menu = client.menu("abu ali")

      expect(menu).not_to be_not_modified
      expect(menu.data).to eq("restaurant_slug" => "abu ali", "categories" => [])
      expect(menu.etag).to eq('"v1"')
      expect(sent.last.uri.path).to eq("/partner/v1/restaurants/abu%20ali/menu")
      expect(sent.last["If-None-Match"]).to be_nil
    end

    it "sends the etag it holds and reports a 304 as not modified" do
      answer(304, nil, "ETag" => '"v1"')

      menu = client.menu("abu-ali", etag: '"v1"')

      expect(sent.last["If-None-Match"]).to eq('"v1"')
      expect(menu).to be_not_modified
      expect(menu.etag).to eq('"v1"')
    end

    it "raises NotFound when off, so nothing can be ordered" do
      off = described_class.new(base_url: nil, partner_key: nil)

      expect { off.menu("abu-ali") }.to raise_error(Dorfsys::NotFound)
      expect(Net::HTTP).not_to have_received(:start)
    end
  end

  describe "errors" do
    it "raises NotFound on 404" do
      answer(404, dorfsys_error("not_found"))
      expect { client.menu("x") }.to raise_error(Dorfsys::NotFound) { |e| expect(e.status).to eq(404) }
    end

    it "raises AuthError on 401 and 403" do
      answer(401, dorfsys_error("unauthorized"))
      answer(403, "")
      expect { client.restaurants }.to raise_error(Dorfsys::AuthError)
      expect { client.restaurants }.to raise_error(Dorfsys::AuthError, "DorfSys 403")
    end

    it "raises RateLimited with Retry-After on 429" do
      answer(429, dorfsys_error("rate_limited"), "Retry-After" => "30")
      expect { client.restaurants }.to raise_error(Dorfsys::RateLimited) { |e| expect(e.retry_after).to eq(30) }
    end

    it "raises Refused with DorfSys's code, Arabic message and details on another 4xx" do
      answer(422, dorfsys_error("restaurant_closed", "المطعم مغلق الآن"))

      expect { client.menu("abu-ali") }.to raise_error(Dorfsys::Refused) { |e|
        expect(e.code).to eq("restaurant_closed")
        expect(e.message).to eq("المطعم مغلق الآن")
        expect(e.details).to eq("items" => [ 41 ])
        expect(e.status).to eq(422)
      }
    end

    it "raises Unavailable on 5xx, even with an HTML body" do
      answer(502, "<html>Bad Gateway</html>")
      expect { client.restaurants }.to raise_error(Dorfsys::Unavailable, "DorfSys 502")
    end

    it "raises Unavailable on a timeout or a refused connection" do
      allow(Net::HTTP).to receive(:start).and_raise(Net::OpenTimeout)
      expect { client.restaurants }.to raise_error(Dorfsys::Unavailable, /OpenTimeout/)

      allow(Net::HTTP).to receive(:start).and_raise(Errno::ECONNREFUSED)
      expect { client.restaurants }.to raise_error(Dorfsys::Unavailable, /ECONNREFUSED/)
    end

    it "raises Unavailable on a 200 that isn't the contract" do
      answer(200, "not json")
      answer(200, [ 1, 2 ])
      answer(200, { restaurants: [] })

      3.times { expect { client.restaurants }.to raise_error(Dorfsys::Unavailable) }
    end
  end

  it "is what Dorfsys.client builds from ENV" do
    Dorfsys.reset!
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("DORFSYS_API_URL").and_return("https://dorfsys.test")
    allow(ENV).to receive(:[]).with("DORFSYS_PARTNER_KEY").and_return("pk_env")

    expect(Dorfsys.client).to be_a(described_class).and be_enabled
  end
end
