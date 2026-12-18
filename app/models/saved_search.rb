# == Schema Information
#
# Table name: saved_searches
#
#  id               :bigint           not null, primary key
#  filters          :jsonb            not null
#  is_enabled       :boolean          default(TRUE), not null
#  label            :string           not null
#  last_notified_at :datetime
#  last_opened_at   :datetime
#  pending_since    :datetime
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  category_id      :bigint           not null
#  user_id          :bigint           not null
#
# Indexes
#
#  index_saved_searches_enabled_on_category_id     (category_id) WHERE is_enabled
#  index_saved_searches_on_category_id             (category_id)
#  index_saved_searches_on_user_id_and_created_at  (user_id,created_at)
#
# Foreign Keys
#
#  fk_rails_...  (category_id => listing_categories.id)
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
# A user's alert on the real estate market (نبهني): the market's filters (Listings::Filter) saved
# under a label. When a listing that matches is approved, its owner gets a push
# (SavedSearches::Notify), at most one per search per PUSH_GAP; matches within the gap are batched.
#
# `category` is the real estate parent or a sub-type; `filters` the other filters, stored normalized.
# new_matches_count counts the market's matches approved since the user last opened it.
class SavedSearch < ApplicationRecord
  MAX_PER_USER = Listing::CONFIG.max_saved_searches
  PUSH_GAP = Listing::CONFIG.saved_search_push_gap_minutes.minutes

  belongs_to :user, inverse_of: :saved_searches
  belongs_to :category, class_name: "ListingCategory"

  scope :enabled, -> { where(is_enabled: true) }

  normalizes :label, with: ->(label) { label.squish.presence }

  validates :label, presence: true, length: { maximum: 60 }
  validate :category_is_real_estate

  before_validation :default_label
  # A digest waiting when the search is switched off would never be sent, and would keep the
  # matches after it from scheduling another (SavedSearches::Notify).
  before_save -> { self.pending_since = nil }, unless: :is_enabled

  # Raw filters (params), normalized and checked; a bad value raises ActionController::ParameterMissing.
  def filters_input=(raw)
    self.filters = Listings::Filter.normalize(raw).except("category_id")
  end

  # The market's listings this search finds.
  def listings = Listings::Filter.apply(Listing.visible, filters.merge("category_id" => category_id.to_s))

  def matches?(listing) = listings.exists?(listing.id)

  def new_matches_count = listings.where(first_approved_at: (last_opened_at || created_at)..).count

  # The line under the label: "٢–٣ أوض · لحد ٢٬٥٠٠ ج".
  def summary = SavedSearches::Summary.for(self)

  private

  def default_label
    return if label.present? || category.nil?

    deal = { "sale" => "للبيع", "rent" => "للإيجار" }[filters.to_h["deal_type"]]
    self.label = [ category.name, deal ].compact.join(" ")
  end

  def category_is_real_estate
    errors.add(:category, I18n.t("listing_attributes.errors.saved_search_category")) unless category&.real_estate?
  end
end
