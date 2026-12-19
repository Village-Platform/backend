# == Schema Information
#
# Table name: listing_categories
#
#  id         :bigint           not null, primary key
#  active     :boolean          default(TRUE), not null
#  icon       :string
#  key        :string
#  name       :string           not null
#  position   :integer          default(0), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  parent_id  :bigint
#
# Indexes
#
#  index_listing_categories_on_active_and_position  (active,position)
#  index_listing_categories_on_key                  (key) UNIQUE WHERE (key IS NOT NULL)
#  index_listing_categories_on_name                 (name) UNIQUE
#  index_listing_categories_on_parent_id            (parent_id)
#
# Foreign Keys
#
#  fk_rails_...  (parent_id => listing_categories.id)
#
class ListingCategory < ApplicationRecord
  # `icon` is a key the apps map to a built-in symbol (phones, furniture, ...), like Category#icon.
  # `key` names a category the code knows (real_estate and its sub-types, RealEstate::Catalog); the
  # others have none.
  #
  # A category may have sub-types (the real estate section: شقة, بيت, …). A listing then sits in a
  # sub-type, never in the parent; browsing the parent shows all of them.
  belongs_to :parent, class_name: "ListingCategory", optional: true, inverse_of: :children
  has_many :children, -> { order(:position, :id) }, class_name: "ListingCategory", foreign_key: :parent_id,
                      inverse_of: :parent, dependent: :restrict_with_error
  has_many :listings, foreign_key: :category_id, inverse_of: :category, dependent: :restrict_with_error
  has_many :attribute_definitions, -> { ordered }, class_name: "ListingAttributeDefinition", foreign_key: :category_id,
                                                   inverse_of: :category, dependent: :destroy

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, :id) }
  scope :roots, -> { where(parent_id: nil) }
  scope :real_estate, -> {
    root = where(key: RealEstate::Catalog::ROOT_KEY)
    where(id: root.select(:id)).or(where(parent_id: root.select(:id)))
  }

  validates :name, presence: true, uniqueness: { case_sensitive: false }, length: { maximum: 100 }
  validates :icon, length: { maximum: 50 }, format: { with: /\A[a-z0-9_]+\z/ }, allow_blank: true
  validates :key, uniqueness: true, format: { with: /\A[a-z][a-z0-9_]*\z/ }, allow_nil: true
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :one_level_deep
  validate :known_category_stays_in_place, on: :update
  before_destroy :keep_known_category

  # The market's own icons: the keys the apps map to a built-in symbol (real estate's are its keys).
  ICONS = { "phones" => "موبايلات", "appliances" => "أجهزة منزلية", "furniture" => "أثاث",
            "vehicles" => "عربيات", "livestock" => "مواشي", "agriculture" => "زراعة",
            "clothes" => "ملابس", "other" => "أخرى" }.freeze

  def real_estate? = key == RealEstate::Catalog::ROOT_KEY || parent&.key == RealEstate::Catalog::ROOT_KEY

  # The sub-type's key (flat, farm_land, …), or nil outside the real estate section.
  def sub_type = real_estate? && parent_id ? key : nil

  # The code knows it by its key (the real estate section and its sub-types): it can be renamed,
  # reordered and hidden on the dashboard, never deleted or moved.
  def known? = key.present?

  # Has sub-types: listings go in one of those.
  def parent_category? = children.loaded? ? children.any? : children.exists?

  # This category and its sub-types: what browsing it shows.
  def self_and_children_ids = [ id, *children.ids ]

  # The fields a listing here fills in: the parent's (shared by every sub-type) first, then its own.
  def attribute_definitions_with_parent
    (parent ? parent.attribute_definitions.to_a : []) + attribute_definitions.to_a
  end

  def max_images = real_estate? ? MarketSettings.real_estate_max_images : Listing::MAX_IMAGES
  def listing_duration = real_estate? ? MarketSettings.real_estate_listing_days.days : MarketSettings.listing_duration

  # Price units a listing of this sub-type may use, by deal ("sale" / "rent"); empty outside real estate.
  def price_units = RealEstate::Catalog::PRICE_UNITS.fetch(sub_type.to_s, {})

  private

  def one_level_deep
    errors.add(:parent, :invalid) if parent && (parent.parent_id || parent_id == id)
  end

  def known_category_stays_in_place
    errors.add(:base, "لا يمكن تغيير مفتاح هذا القسم أو مكانه، فالتطبيق يعتمد عليه.") if key_was.present? && (key_changed? || parent_id_changed?)
  end

  def keep_known_category
    return unless known?

    errors.add(:base, "«#{name}» يعتمد عليه التطبيق ولا يمكن حذفه. يمكنك إخفاؤه بإلغاء التفعيل.")
    throw :abort
  end
end
