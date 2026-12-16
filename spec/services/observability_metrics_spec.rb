require "rails_helper"

RSpec.describe Observability::Metrics do
  it "is a no-op until installed" do
    expect { described_class.increment(:api_errors, code: "not_found", status: 404) }.not_to raise_error
  end

  it "rejects attributes a metric does not declare, so ids never become labels" do
    expect { described_class.increment(:api_errors, code: "not_found", user_id: 1) }
      .to raise_error(ArgumentError, /user_id/)
  end

  it "rejects unknown metrics" do
    expect { described_class.increment(:typo) }.to raise_error(ArgumentError, /typo/)
  end

  it "drops undeclared attributes in production instead of failing the request", :metrics do
    allow(Rails.env).to receive(:production?).and_return(true)

    described_class.increment(:api_errors, code: "not_found", status: 404, user_id: 1)

    expect(metric_points("aghour.api.errors").map(&:attributes)).to eq([ { "code" => "not_found", "status" => 404 } ])
  end

  it "starts closed-set counters at zero, so the first increase() is visible", :metrics do
    expect(metric_points("aghour.push.campaigns").map(&:attributes))
      .to contain_exactly({ "result" => "sent" }, { "result" => "failed" }, { "result" => "canceled" })
    expect(metric_value("aghour.push.campaigns")).to eq(0)
  end

  it "uses the declared histogram buckets", :metrics do
    described_class.record(:http_request_duration, 0.02, "http.route" => "firms#index", "http.request.method" => "GET",
                                                          "http.response.status_code" => 200, "app.surface" => "api")

    point = metric_points("http.server.request.duration").sole
    expect(point.explicit_bounds.first).to eq(0.005)
  end
end
