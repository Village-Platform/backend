# == Schema Information
#
# Table name: listings
#
#  id               :bigint           not null, primary key
#  approved_at      :datetime
#  condition        :integer          not null
#  deleted_at       :datetime
#  description      :text
#  expires_at       :datetime
#  flag_reason      :string
#  flagged_at       :datetime
#  location_note    :string
#  price            :integer
#  price_type       :integer          not null
#  rejection_reason :text
#  reviewed_at      :datetime
#  sold_at          :datetime
#  status           :integer          default("pending"), not null
#  title            :string           not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  category_id      :bigint           not null
#  owner_id         :bigint           not null
#  reviewed_by_id   :bigint
#
# Indexes
#
#  index_listings_active_on_expires_at                      (expires_at) WHERE (status = 1)
#  index_listings_on_category_id                            (category_id)
#  index_listings_on_owner_id_and_status                    (owner_id,status)
#  index_listings_on_search_text_trigram                    (translate(lower((((title)::text || ' '::text) || COALESCE(description, ''::text))), 'أإآٱةىًٌٍَُِّْـ'::text, 'ااااهي'::text) gin_trgm_ops) USING gin
#  index_listings_on_status_and_category_id_and_created_at  (status,category_id,created_at)
#
# Foreign Keys
#
#  fk_rails_...  (category_id => listing_categories.id)
#  fk_rails_...  (owner_id => users.id)
#  fk_rails_...  (reviewed_by_id => users.id)
#
# Check Constraints
#
#  listings_price_matches_price_type  (price_type = 2 AND price IS NULL OR price_type <> 2 AND price > 0)
#
# An item a resident offers for sale in the marketplace (سوق أجهور).
#
# pending  -> submitted or edited, waiting for review
# active   -> approved; shows in the market until expires_at
# rejected -> refused in review, rejection_reason set; the owner edits it back to pending
# sold     -> closed by the owner; final
# expired  -> closed when expires_at passed; the owner can renew it
class Listing < ApplicationRecord
  acts_as_paranoid

  # Set in config/marketplace.yml (and ENV): how long an approved or renewed listing stays in the
  # market, the per-user limits (Listings::Limits), the reports that send a listing back to review,
  # and the words that flag one (#blocked_words).
  CONFIG = Rails.configuration.x.marketplace
  DURATION = CONFIG.listing_days.days
  MAX_OPEN = CONFIG.max_open_listings
  MAX_PER_DAY = CONFIG.max_listings_per_day
  REPORTS_TO_REVIEW = CONFIG.reports_to_review
  BLOCKED_WORDS = CONFIG.blocked_words.to_a.freeze
  MAX_IMAGES = 5
  # Fits the integer column with room to spare; nothing sold in the village costs more.
  MAX_PRICE = 100_000_000
  # Reports since the last approval that send an active listing back to review.
  REPORTS_TO_REVIEW = 3

  # Arabic spellings people mix up, folded the same way on both sides of a search: أ إ آ ٱ -> ا,
  # ة -> ه, ى -> ي, and the diacritics and tatweel dropped. "تلاجه" finds "تلاجة".
  SEARCH_FOLD_FROM = "أإآٱةى".freeze
  SEARCH_FOLD_TO = "ااااهي".freeze
  SEARCH_DROP = "ًٌٍَُِّْـ".freeze
  # Matches the expression index index_listings_on_search_text_trigram. translate() drops the
  # characters it has no replacement for.
  SEARCH_TEXT = "translate(lower(((listings.title)::text || ' '::text) || COALESCE(listings.description, ''::text)), " \
                "'#{SEARCH_FOLD_FROM}#{SEARCH_DROP}'::text, '#{SEARCH_FOLD_TO}'::text)".freeze

  # Arabic spellings people mix up, folded the same way on both sides of a search: أ إ آ ٱ -> ا,
  # ة -> ه, ى -> ي, and the diacritics and tatweel dropped. "تلاجه" finds "تلاجة".
  SEARCH_FOLD_FROM = ArabicText::FOLD_FROM
  SEARCH_FOLD_TO = ArabicText::FOLD_TO
  SEARCH_DROP = ArabicText::DROP
  # Matches the expression index index_listings_on_search_text_trigram. translate() drops the
  # characters it has no replacement for.
  SEARCH_TEXT = "translate(lower(((listings.title)::text || ' '::text) || COALESCE(listings.description, ''::text)), " \
                "'#{SEARCH_FOLD_FROM}#{SEARCH_DROP}'::text, '#{SEARCH_FOLD_TO}'::text)".freeze

  enum :status, { pending: 0, active: 1, rejected: 2, sold: 3, expired: 4 }, default: :pending, validate: true
  enum :price_type, { fixed: 0, negotiable: 1, free: 2 }, prefix: :price, validate: true
  # Prefixed: an unprefixed `new` would define Listing.new as a scope.
  enum :condition, { new: 0, like_new: 1, used: 2 }, prefix: true, validate: true

  belongs_to :owner, class_name: "User", inverse_of: :listings, with_deleted: true
  belongs_to :category, class_name: "ListingCategory", inverse_of: :listings
  belongs_to :reviewed_by, class_name: "User", optional: true, with_deleted: true

  # A soft delete runs these too (acts_as_paranoid runs the destroy callbacks): the photos go,
  # and the listing leaves everyone's favorites. Reports stay for moderation; the database
  # removes them only when the row itself is deleted.
  has_many :images, -> { order(:position, :id) }, class_name: "ListingImage", inverse_of: :listing,
                    dependent: :destroy, autosave: true, validate: false
  has_many :favorites, class_name: "ListingFavorite", inverse_of: :listing, dependent: :delete_all
  has_many :reports, class_name: "ListingReport", inverse_of: :listing, dependent: nil

  normalizes :title, with: ->(title) { title.strip }
  normalizes :description, :location_note, with: ->(text) { text.strip.presence }

  # What the market shows. Read public listings through this scope, so the rule stays in one place.
  scope :visible, -> { active.where(expires_at: Time.current..) }
  scope :latest_first, -> { order(created_at: :desc, id: :desc) }
  # Every word of the term, anywhere in the title or description.
  scope :search, ->(term) {
    fold_search(term).split.uniq.inject(all) do |scope, word|
      scope.where("#{SEARCH_TEXT} LIKE ?", "%#{sanitize_sql_like(word)}%")
    end
  }

  validates :title, presence: true, length: { in: 3..80 }
  validates :description, length: { maximum: 1000 }
  validates :location_note, length: { maximum: 100 }
  # The database enforces the same rule (listings_price_matches_price_type).
  validates :price, absence: true, if: :price_free?
  validates :price, presence: true,
                    numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_PRICE },
                    unless: :price_free?
  validate :images_are_valid, if: :images_changing?
  validate :category_is_active, if: -> { category && will_save_change_to_category_id? }

  def self.fold_search(text)
    ArabicText.fold(text)
  end

  # The price as the apps print it: "٤٬٥٠٠ ج", "٤٬٥٠٠ ج · قابل للتفاوض", "ببلاش".
  def price_text
    return "ببلاش" if price_free?

    text = "#{ArabicText.digits(price.to_fs(:delimited, delimiter: "٬"))} ج"
    price_negotiable? ? "#{text} · قابل للتفاوض" : text
  end

  # The configured blocked words in the title or description, compared after Arabic folding.
  def blocked_words
    text = self.class.fold_search("#{title} #{description}")
    BLOCKED_WORDS.select { |word| text.include?(self.class.fold_search(word)) }
  end

  def days_left
    return unless active? && expires_at

    [ ((expires_at - Time.current) / 1.day).ceil, 0 ].max
  end

  private

  def images_changing?
    new_record? || images.target.any? { |image| image.new_record? || image.marked_for_destruction? }
  end

  def images_are_valid
    kept = images.reject(&:marked_for_destruction?)
    errors.add(:images, I18n.t("errors.api.images_required")) if kept.empty?
    errors.add(:images, I18n.t("errors.api.too_many_images", count: MAX_IMAGES)) if kept.size > MAX_IMAGES
    kept.select(&:new_record?).reject(&:valid?).each do |image|
      image.errors[:file].each { |message| errors.add(:images, message) }
    end
  end

  def category_is_active
    errors.add(:category, :inclusion) unless category.active?
  end
end
