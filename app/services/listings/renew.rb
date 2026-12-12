module Listings
  # The owner puts an expired listing back in the market for another Listing::DURATION, without
  # review: it was approved as it is. (An expired listing edited in a way that needs review turns
  # pending at the edit, Listings::Update, so it never reaches this.)
  class Renew
    def self.call(listing:)
      listing.with_lock do
        raise StateError, "listing_not_expired" unless listing.expired?

        Limits.check_open!(listing.owner, except: listing)

        listing.update!(status: :active, expires_at: Listing::DURATION.from_now)
      end
      listing
    end
  end
end
