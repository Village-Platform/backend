module Listings
  # Creates a listing with its photos (uploaded files, in order; the first is the cover). Every new
  # listing waits for review, whoever posts it, within the owner's limits (Listings::Limits).
  class Create
    def self.call(owner:, attributes:, images:) = new(owner:, attributes:, images:).call

    def initialize(owner:, attributes:, images:)
      @owner = owner
      @attributes = attributes
      @images = images
    end

    def call
      listing = Listing.transaction do
        # Both limits count this owner's rows; the lock stops two parallel creates passing them.
        @owner.lock!
        Limits.check_daily!(@owner)
        Limits.check_open!(@owner)
        build.tap(&:save!)
      end
      SlackActivity.submitted(listing, kind: "listing", author: @owner, name: listing.display_title)
      listing
    end

    private

    def build
      listing = @owner.listings.build(@attributes)
      listing.status = :pending
      @images.each_with_index { |file, position| listing.images.build(file:, position:) }
      Screening.call(listing)
      listing
    end
  end
end
