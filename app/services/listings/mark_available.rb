module Listings
  # "متاحة تاني": the owner puts a rented listing back on the market for another Listing#duration,
  # without review. It was approved as it is: an edit that needs review turns it pending at the
  # edit (Listings::Update), so nothing unseen is published here.
  class MarkAvailable
    def self.call(listing:)
      listing.with_lock do
        raise StateError, "listing_not_rented" unless listing.rented?

        Limits.check_open!(listing.owner, except: listing)
        listing.update!(status: :active, rented_at: nil, expires_at: listing.duration.from_now)
      end
      listing
    end
  end
end
