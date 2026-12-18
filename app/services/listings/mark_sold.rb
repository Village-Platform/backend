module Listings
  # The owner closes an active listing as sold. Final: it leaves the market and cannot be edited.
  # A real estate listing for rent is closed as rented instead (Listings::MarkRented).
  class MarkSold
    def self.call(listing:)
      listing.with_lock do
        raise StateError, "listing_not_active" unless listing.active?
        raise StateError, "listing_for_rent" if listing.for_rent?

        listing.update!(status: :sold, sold_at: Time.current)
      end
      listing
    end
  end
end
