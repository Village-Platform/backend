# == Schema Information
#
# Table name: listing_categories
#
#  id         :bigint           not null, primary key
#  active     :boolean          default(TRUE), not null
#  icon       :string
#  name       :string           not null
#  position   :integer          default(0), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#
# Indexes
#
#  index_listing_categories_on_active_and_position  (active,position)
#  index_listing_categories_on_name                 (name) UNIQUE
#
class ListingCategory < ApplicationRecord
  # `icon` is a key the apps map to a built-in symbol (phones, furniture, ...), like Category#icon.
  has_many :listings, foreign_key: :category_id, inverse_of: :category, dependent: :restrict_with_error

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, :id) }

  validates :name, presence: true, uniqueness: { case_sensitive: false }, length: { maximum: 100 }
  validates :icon, length: { maximum: 50 }, format: { with: /\A[a-z0-9_]+\z/ }, allow_blank: true
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
