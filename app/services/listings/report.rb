module Listings
  # A user's report of a listing, one per user (a second one is ActiveRecord::RecordNotUnique).
  # MarketSettings.reports_to_review reports since the listing was last approved take an active listing
  # out of the market: it turns pending and flagged_at marks it for the reviewers.
  class Report
    def self.call(listing:, reporter:, reason:, note: nil) = new(listing:, reporter:, reason:, note:).call

    def initialize(listing:, reporter:, reason:, note:)
      @listing = listing
      @reporter = reporter
      @reason = reason
      @note = note
    end

    def call
      # The lock makes concurrent reports count each other, so the threshold is crossed once.
      @listing.with_lock do
        report = @listing.reports.create!(reporter: @reporter, reason: @reason, note: @note)
        if threshold_reached?
          @listing.update!(status: :pending, flagged_at: Time.current,
                           flag_reason: "#{Limits.arabic_digits(MarketSettings.reports_to_review)} بلاغات")
        end
        report
      end
    end

    private

    def threshold_reached?
      return false unless @listing.active?

      since = @listing.approved_at || @listing.created_at
      @listing.reports.where(created_at: since..).count >= MarketSettings.reports_to_review
    end
  end
end
