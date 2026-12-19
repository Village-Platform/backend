module Listings
  # A super admin's change to a listing's status from the dashboard. Unlike the owner's own actions
  # (Renew, MarkSold, MarkRented, MarkAvailable), these skip the owner's limits and send nothing:
  # they set things right, for the owner or after a mistake.
  #
  # republish: active, expired, rented or sold -> active for Listing#duration from now.
  # expire:    active -> expired now.
  # close:     active or expired -> sold, or rented for a rent listing.
  # restore:   brings a deleted listing back, in the status it had.
  module Moderate
    module_function

    def republish(listing)
      change(listing, %w[ active expired rented sold ]) do
        listing.update!(status: :active, expires_at: listing.duration.from_now, sold_at: nil, rented_at: nil)
      end
    end

    def expire(listing)
      change(listing, %w[ active ]) { listing.update!(status: :expired, expires_at: Time.current) }
    end

    def close(listing)
      change(listing, %w[ active expired ]) do
        if listing.for_rent?
          listing.update!(status: :rented, rented_at: Time.current)
        else
          listing.update!(status: :sold, sold_at: Time.current)
        end
      end
    end

    def restore(listing)
      raise StateError, "listing_not_deleted" unless listing.deleted?

      listing.recover
      listing
    end

    def change(listing, from)
      listing.with_lock do
        raise StateError, "listing_status" unless from.include?(listing.status)

        yield
      end
      listing
    end
    private_class_method :change
  end
end
