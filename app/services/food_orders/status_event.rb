module FoodOrders
  # One "order.status_changed" event from DorfSys: tells the user in their inbox, and with a push
  # for the steps worth one (docs/food-ordering.md, "Status updates"). We keep no copy of the order;
  # the tap opens it by its tracking token, which the app reads from DorfSys.
  #
  # Events can come twice or out of order: the event id is the dedupe_key, and the text says the
  # status in the event. An unknown user (a deleted account) or status is accepted and ignored.
  class StatusEvent
    TYPE = "order.status_changed".freeze
    # Accepted, out for delivery, delivered and cancelled buzz the phone; the steps in the kitchen
    # only update the inbox.
    PUSHED = %w[ received out_for_delivery delivered cancelled ].freeze
    QUIET = %w[ preparing ready ].freeze
    CANCEL_REASONS = %w[ rejected expired customer_cancelled staff_cancelled ].freeze

    Invalid = Class.new(StandardError)

    def self.call(event) = new(event).call

    def initialize(event)
      @event = event
    end

    # The notification, or nil when there is nothing to tell (or it was told already).
    def call
      raise Invalid, "unexpected event" unless @event.is_a?(Hash)
      return if @event["type"] != TYPE

      id, user_id, order = @event.values_at("id", "aghour_user_id", "order")
      raise Invalid, "id, aghour_user_id and order are required" unless id.is_a?(String) && id.present? &&
                                                                        user_id.is_a?(String) && order.is_a?(Hash)

      token, restaurant, status = order.values_at("tracking_token", "restaurant_name", "status")
      raise Invalid, "order is incomplete" unless [ token, restaurant, status ].all? { |v| v.is_a?(String) && v.present? }

      text_key = text_key(status, order["cancel_reason"])
      return if text_key.nil?

      user = User.find_by(id: Integer(user_id, 10, exception: false))
      return if user.nil?

      Notifier.notify(
        user:,
        kind: :food_order_status,
        dedupe_key: "dorfsys:#{id.first(100)}",
        push: PUSHED.include?(status),
        destination: Notifications::Destination.new(screen: "food_order", id: token),
        data: { "type" => "food_order_status", "status" => status, "cancel_reason" => order["cancel_reason"].to_s },
        title: I18n.t("food_orders.statuses.#{text_key}.title", locale: I18n.default_locale),
        body: I18n.t("food_orders.statuses.#{text_key}.body", restaurant:, locale: I18n.default_locale)
      )
    end

    private

    def text_key(status, cancel_reason)
      return status if PUSHED.include?(status) && status != "cancelled"
      return status if QUIET.include?(status)
      return unless status == "cancelled"

      CANCEL_REASONS.include?(cancel_reason) ? cancel_reason : "staff_cancelled"
    end
  end
end
