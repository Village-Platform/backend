module Listings
  # Creates a listing with its photos (uploaded files, in order; the first is the cover). Every new
  # listing waits for review, whoever posts it.
  class Create
    def self.call(owner:, attributes:, images:) = new(owner:, attributes:, images:).call

    def initialize(owner:, attributes:, images:)
      @owner = owner
      @attributes = attributes
      @images = images
    end

    def call
      listing = @owner.listings.build(@attributes)
      listing.status = :pending
      @images.each_with_index { |file, position| listing.images.build(file:, position:) }
      listing.save!
      SlackActivity.submitted(listing, kind: "listing", author: @owner, name: listing.title)
      listing
    end
  end
end
