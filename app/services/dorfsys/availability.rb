module Dorfsys
  # Whether a firm takes food orders through DorfSys, for the firm JSON's `ordering` and the menu.
  #
  # A firm is listed when the food_ordering flag is on, the firm is visible and linked
  # (firms.dorfsys_slug), and DorfSys lists its restaurant as opted in to Aghour. It is `available`
  # (the order button) when DorfSys also says the restaurant is accepting orders now.
  #
  # DorfSys's restaurant list is cached for TTL, and a failure is cached as "no restaurants" for
  # TTL too, so at most one request a minute waits on DorfSys (up to the client's timeouts) and the
  # firm list never depends on it. Everything fails closed.
  class Availability
    CACHE_KEY = "dorfsys:restaurants".freeze
    TTL = 60.seconds

    Status = Data.define(:available, :open_now)
    OFF = Status.new(available: false, open_now: nil)

    # The instance for this request (Current), so a firm list reads the flag and the cache once.
    def self.current
      Current.dorfsys_availability ||= new
    end

    def self.for(firm) = current.for(firm)

    def self.restaurant_for(firm) = current.restaurant_for(firm)

    # { slug => restaurant hash } from DorfSys, cached.
    def self.restaurants
      Rails.cache.fetch(CACHE_KEY, expires_in: TTL) do
        Dorfsys.client.restaurants.index_by { _1["slug"] }
      rescue Dorfsys::Error => e
        Rails.logger.warn("[Dorfsys] restaurant list unavailable, nothing is orderable for #{TTL.inspect}: #{e.class}: #{e.message}")
        {}
      end
    end

    # DorfSys's restaurant hash for a firm that is listed, or nil.
    def restaurant_for(firm)
      return if firm.dorfsys_slug.blank? || !firm.visible? || !enabled?

      restaurants[firm.dorfsys_slug]
    end

    def for(firm)
      restaurant = restaurant_for(firm)
      return OFF unless restaurant

      Status.new(available: restaurant["accepting_orders"] == true, open_now: restaurant["open_now"] == true)
    end

    private

    # Both read lazily: a page of firms with none linked costs no query and no cache read.
    def enabled?
      return @enabled if defined?(@enabled)

      @enabled = FeatureFlag.enabled?(:food_ordering)
    end

    def restaurants
      @restaurants ||= self.class.restaurants
    end
  end
end
