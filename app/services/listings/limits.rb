module Listings
  # Per-user caps from MarketSettings, raised as 403s (Submissions::LimitError):
  # - MarketSettings.max_open_listings listings pending or active at once. Checked whenever a listing would
  #   become one of them: created, renewed, or resubmitted from rejected or expired;
  # - MarketSettings.max_listings_per_day new listings in 24 hours, deleted ones included, so deleting does
  #   not reset it.
  module Limits
    OPEN_STATUSES = %w[ pending active ].freeze

    def self.check_open!(owner, except: nil)
      scope = owner.listings.where(status: OPEN_STATUSES)
      scope = scope.where.not(id: except.id) if except&.persisted?
      return if scope.count < MarketSettings.max_open_listings

      raise Submissions::LimitError.new("listing_limit_reached", count: arabic_digits(MarketSettings.max_open_listings))
    end

    def self.check_daily!(owner)
      return if owner.listings.with_deleted.where(created_at: 1.day.ago..).count < MarketSettings.max_listings_per_day

      raise Submissions::LimitError.new("listing_daily_limit", count: arabic_digits(MarketSettings.max_listings_per_day))
    end

    def self.arabic_digits(number) = ArabicText.digits(number)
  end
end
