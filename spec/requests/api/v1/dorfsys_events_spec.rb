require "rails_helper"

RSpec.describe "DorfSys order events", type: :request do
  include ActiveJob::TestHelper

  let(:secret) { "s" * 40 }
  let(:user) { create(:user) }
  let!(:device) { create(:device, user:) }

  around do |example|
    previous = ENV.to_h.slice("DORFSYS_WEBHOOK_SECRET", "API_TOKEN_REQUIRED")
    ENV["DORFSYS_WEBHOOK_SECRET"] = secret
    ENV["API_TOKEN_REQUIRED"] = "1" # DorfSys holds no token of ours: the signature is enough
    example.run
  ensure
    %w[ DORFSYS_WEBHOOK_SECRET API_TOKEN_REQUIRED ].each { |name| ENV[name] = previous[name] }
  end

  def event(status: "out_for_delivery", cancel_reason: nil, id: "evt_1", user_id: user.id.to_s)
    {
      id:, type: "order.status_changed", occurred_at: "2026-12-17T14:02:10Z", aghour_user_id: user_id,
      order: { tracking_token: "tok_abc", restaurant_name: "مطعم أبو علي", status:, cancel_reason: }
    }
  end

  def signature(body, at: Time.current, with: secret)
    "t=#{at.to_i},v1=#{OpenSSL::HMAC.hexdigest("SHA256", with, "#{at.to_i}.#{body}")}"
  end

  def post_event(payload, signature_header: nil)
    body = payload.is_a?(String) ? payload : payload.to_json
    post "/api/v1/dorfsys/events", params: body,
                                   headers: { "Content-Type" => "application/json",
                                              "X-Dorfsys-Signature" => signature_header || signature(body) }
  end

  def food_notifications = Notification.where(kind: :food_order_status)

  describe "POST /api/v1/dorfsys/events" do
    {
      "received" => [ nil, "طلبك اتقبل", "«مطعم أبو علي» قبل طلبك وبيبدأ يجهّزه." ],
      "out_for_delivery" => [ nil, "طلبك في الطريق", "طلبك من «مطعم أبو علي» خرج مع الطيار وجايلك." ],
      "delivered" => [ nil, "طلبك وصل", "طلبك من «مطعم أبو علي» وصل. بالهنا والشفا!" ],
      "cancelled/rejected" => [ "rejected", "طلبك اترفض", "«مطعم أبو علي» مقدرش ياخد طلبك المرة دي." ],
      "cancelled/expired" => [ "expired", "طلبك اتلغى", "«مطعم أبو علي» مردّش على طلبك في الوقت، فاتلغى." ],
      "cancelled/customer_cancelled" => [ "customer_cancelled", "طلبك اتلغى", "لغيت طلبك من «مطعم أبو علي»." ],
      "cancelled/staff_cancelled" => [ "staff_cancelled", "طلبك اتلغى", "«مطعم أبو علي» لغى طلبك." ]
    }.each do |name, (reason, title, body)|
      it "tells the user in the inbox and with a push: #{name}" do
        status = name.split("/").first
        perform_enqueued_jobs { post_event(event(status:, cancel_reason: reason)) }

        expect(response).to have_http_status(:ok)
        notification = food_notifications.sole
        expect(notification).to have_attributes(user:, title:, body:, dedupe_key: "dorfsys:evt_1")
        expect(notification.data).to include("screen" => "food_order", "id" => "tok_abc", "status" => status)

        push = Fcm.client.deliveries.sole
        expect(push[:token]).to eq(device.token)
        expect(push[:data]).to include("screen" => "food_order", "id" => "tok_abc", "kind" => "food_order_status",
                                       "notification_id" => notification.id.to_s)
      end
    end

    %w[ preparing ready ].each do |status|
      it "updates the inbox without a push: #{status}" do
        perform_enqueued_jobs { post_event(event(status:)) }

        expect(response).to have_http_status(:ok)
        expect(food_notifications.sole.title).to eq(status == "ready" ? "طلبك جاهز" : "طلبك بيتجهّز")
        expect(Fcm.client.deliveries).to be_empty
      end
    end

    it "tells the user once when the same event comes twice" do
      perform_enqueued_jobs do
        2.times { post_event(event) }
      end

      expect(response).to have_http_status(:ok)
      expect(food_notifications.count).to eq(1)
      expect(Fcm.client.deliveries.size).to eq(1)
    end

    it "accepts an event for a user we don't have, and tells no one" do
      post_event(event(user_id: "999999"))
      post_event(event(id: "evt_2", user_id: "not-a-number"))

      expect(response).to have_http_status(:ok)
      expect(food_notifications).to be_empty
    end

    it "accepts and ignores an event type or status it doesn't know" do
      post_event(event.merge(type: "order.something_else"))
      expect(response).to have_http_status(:ok)
      post_event(event(status: "pending"))
      expect(response).to have_http_status(:ok)

      expect(food_notifications).to be_empty
    end

    it "refuses a bad signature" do
      body = event.to_json
      post_event(body, signature_header: signature(body, with: "w" * 40))
      expect(response).to have_http_status(:unauthorized)

      post_event(body, signature_header: signature(body.sub("tok_abc", "tok_xyz")))
      expect(response).to have_http_status(:unauthorized)

      post_event(body, signature_header: "garbage")
      expect(response).to have_http_status(:unauthorized)
      expect(json.dig("error", "code")).to eq("unauthorized")
      expect(food_notifications).to be_empty
    end

    it "refuses a timestamp more than 5 minutes off" do
      body = event.to_json
      post_event(body, signature_header: signature(body, at: 6.minutes.ago))
      expect(response).to have_http_status(:unauthorized)
      post_event(body, signature_header: signature(body, at: 6.minutes.from_now))
      expect(response).to have_http_status(:unauthorized)

      post_event(body, signature_header: signature(body, at: 4.minutes.ago))
      expect(response).to have_http_status(:ok)
    end

    it "refuses everything while the secret is not set" do
      ENV["DORFSYS_WEBHOOK_SECRET"] = ""
      post_event(event.to_json, signature_header: signature(event.to_json, with: ""))

      expect(response).to have_http_status(:unauthorized)
    end

    it "answers 400 to a signed body it can't read" do
      post_event("not json")
      expect(response).to have_http_status(:bad_request)

      post_event(event.merge(order: { status: "delivered" }))
      expect(response).to have_http_status(:bad_request)
    end
  end
end
