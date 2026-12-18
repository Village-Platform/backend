module Listings
  # The owner closes an active rent listing as rented (اتأجر). Unlike sold, it can come back:
  # Listings::MarkAvailable puts it on the market again.
  class MarkRented
    def self.call(listing:)
      listing.with_lock do
        raise StateError, "listing_not_active" unless listing.active?
        raise StateError, "listing_not_for_rent" unless listing.for_rent?

        listing.update!(status: :rented, rented_at: Time.current)
      end
      listing
    end
  end
end
