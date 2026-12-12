# == Schema Information
#
# Table name: listing_images
#
#  id         :bigint           not null, primary key
#  position   :integer          default(0), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  listing_id :bigint           not null
#
# Indexes
#
#  index_listing_images_on_listing_id_and_position  (listing_id,position)
#
# Foreign Keys
#
#  fk_rails_...  (listing_id => listings.id) ON DELETE => cascade
#
# One photo of a listing. `position` orders them; the lowest is the cover. Listing::MAX_IMAGES
# caps how many a listing has, checked where photos are added.
class ListingImage < ApplicationRecord
  include ImageValidation

  MAX_SIZE = 5.megabytes

  belongs_to :listing, inverse_of: :images

  has_one_attached :file do |attachable|
    attachable.variant :large, resize_to_limit: [ 1280, 1280 ], format: :webp, saver: { quality: 80, strip: true }
    attachable.variant :thumb, resize_to_limit: [ 400, 400 ], format: :webp, saver: { quality: 75, strip: true }
  end

  validates :file, presence: true
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :file_is_valid, if: -> { attachment_changes.key?("file") && file.attached? }

  private

  def file_is_valid
    validate_image(:file, file.blob, max_size: MAX_SIZE, size_label: "5MB")
  end
end
