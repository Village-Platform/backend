module Listings
  # Per-user caps from config/marketplace.yml, raised as 403s (Submissions::LimitError):
  # - Listing::MAX_OPEN listings pending or active at once. Checked whenever a listing would
  #   become one of them: created, renewed, or resubmitted from rejected or expired;
  # - Listing::MAX_PER_DAY new listings in 24 hours, deleted ones included, so deleting does
  #   not reset it.
  module Limits
    OPEN_STATUSES = %w[ pending active ].freeze

    def self.check_open!(owner, except: nil)
      scope = owner.listings.where(status: OPEN_STATUSES)
      scope = scope.where.not(id: except.id) if except&.persisted?
      return if scope.count < Listing::MAX_OPEN

      raise Submissions::LimitError.new("listing_limit_reached", count: arabic_digits(Listing::MAX_OPEN))
    end

    def self.check_daily!(owner)
      return if owner.listings.with_deleted.where(created_at: 1.day.ago..).count < Listing::MAX_PER_DAY

      raise Submissions::LimitError.new("listing_daily_limit", count: arabic_digits(Listing::MAX_PER_DAY))
    end

    def self.arabic_digits(number) = number.to_s.tr("0123456789", "٠١٢٣٤٥٦٧٨٩")
  end
end
