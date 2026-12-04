# == Schema Information
#
# Table name: home_banners
#
#  id          :bigint           not null, primary key
#  active      :boolean          default(TRUE), not null
#  description :text
#  destination :string
#  position    :integer          default(0), not null
#  title       :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#
# Indexes
#
#  index_home_banners_on_active_and_position  (active,position)
#
class HomeBanner < ApplicationRecord
  include ImageValidation

  IMAGE_CONTENT_TYPES = ImageValidation::CONTENT_TYPES
  IMAGE_MAX_SIZE = ImageAttachments::MAX_SIZE

  has_one_attached :image

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, id: :desc) }

  validates :title, presence: true
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :image_is_valid

  private

  def image_is_valid
    unless image.attached?
      errors.add(:image, :blank)
      return
    end

    validate_image(:image, image.blob, max_size: IMAGE_MAX_SIZE, size_label: "4MB")
  end
end
