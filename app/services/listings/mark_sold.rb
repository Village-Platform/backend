module Listings
  # The owner closes an active listing as sold. Final: it leaves the market and cannot be edited.
  class MarkSold
    def self.call(listing:)
      listing.with_lock do
        raise StateError, "listing_not_active" unless listing.active?

        listing.update!(status: :sold, sold_at: Time.current)
      end
      listing
    end
  end
end
