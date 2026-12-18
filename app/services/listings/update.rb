module Listings
  # The owner's edit of a listing: its fields, and optionally its photos as one ordered list.
  #
  # `images` is nil to leave the photos alone, or the full new list in order (the first is the
  # cover). Each item is the id of a photo the listing has, kept, or an uploaded file, added. Photos
  # left out are removed.
  #
  # Whether the edit needs review:
  # - a rejected listing goes back to review on any change (resubmitted, the old reason cleared);
  # - an active, expired or rented listing goes back to review when its title, price or price
  #   type changes, or (real estate) its deal, price unit, rent period or any attribute, or a photo
  #   is added. Removing or reordering photos adds nothing unseen, and the
  #   other fields are not reviewed again (as decided for the marketplace MVP). An expired listing
  #   edited this way is reviewed instead of renewed, so a renewal never publishes unseen changes;
  # - a pending listing stays pending. A sold listing cannot be edited. A rented one edited without
  #   any of those changes stays rented; it goes back on the market with Listings::MarkAvailable.
  class Update
    REVIEWED_FIELDS = %w[ title price price_type deal_type rent_period price_unit specs ].freeze

    def self.call(listing:, attributes: {}, images: nil, specs: nil) = new(listing:, attributes:, images:, specs:).call

    def initialize(listing:, attributes:, images:, specs: nil)
      @listing = listing
      @attributes = attributes
      @images = images
      @specs = specs
    end

    def call
      submitted = false
      # with_lock reloads the row, so everything is assigned inside it: an approval saved at the
      # same moment is either seen here or waits for this save, never overwritten.
      @listing.with_lock do
        raise StateError, "listing_sold" if @listing.sold?

        @listing.assign_attributes(@attributes)
        @listing.attributes_input = @specs if @specs
        apply_images unless @images.nil?
        reopening = @listing.rejected? || @listing.expired? || @listing.rented?
        if (submitted = needs_review?)
          @listing.status = :pending
          @listing.rejection_reason = nil
        end
        Screening.call(@listing)
        submitted ||= @listing.will_save_change_to_status? && @listing.pending?
        Limits.check_open!(@listing.owner, except: @listing) if reopening && @listing.pending?
        @listing.save!
      end
      SlackActivity.submitted(@listing, kind: "listing", author: @listing.owner, name: @listing.display_title) if submitted
      @listing
    end

    private

    def apply_images
      existing = @listing.images.index_by { |image| image.id.to_s }
      @images_added = false
      @images_changed = false

      @images.each_with_index do |item, position|
        image = if item.is_a?(ActionDispatch::Http::UploadedFile)
          @images_added = true
          @listing.images.build(file: item)
        else
          # An id this listing does not have, or the same id twice.
          existing.delete(item.to_s) or raise ActionController::ParameterMissing, :images
        end
        @images_changed ||= image.position != position
        image.position = position
      end

      existing.each_value(&:mark_for_destruction)
      @images_changed ||= existing.any?
    end

    def needs_review?
      if @listing.rejected?
        @listing.changed? || @images_added || @images_changed
      elsif @listing.active? || @listing.expired? || @listing.rented?
        (@listing.changed & REVIEWED_FIELDS).any? || @images_added
      else
        false
      end
    end
  end
end
