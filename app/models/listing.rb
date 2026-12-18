# == Schema Information
#
# Table name: listings
#
#  id               :bigint           not null, primary key
#  advertiser_type  :integer
#  approved_at      :datetime
#  area_m2          :decimal(14, 2)
#  condition        :integer
#  deal_type        :integer
#  deleted_at       :datetime
#  description      :text
#  expires_at       :datetime
#  first_approved_at :datetime
#  flag_reason      :string
#  flagged_at       :datetime
#  is_inspected     :boolean          default(FALSE), not null
#  location_area    :string
#  location_note    :string
#  price            :integer
#  price_type       :integer          not null
#  price_unit       :integer
#  rejection_reason :text
#  rent_period      :integer
#  rented_at        :datetime
#  reviewed_at      :datetime
#  sold_at          :datetime
#  specs            :jsonb            not null
#  status           :integer          default("pending"), not null
#  title            :string
#  total_price      :bigint
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  category_id      :bigint           not null
#  owner_id         :bigint           not null
#  reviewed_by_id   :bigint
#
# Indexes
#
#  index_listings_active_on_category_and_total_price        (category_id,total_price) WHERE (status = 1)
#  index_listings_active_on_expires_at                      (expires_at) WHERE (status = 1)
#  index_listings_on_category_id                            (category_id)
#  index_listings_on_owner_id_and_status                    (owner_id,status)
#  index_listings_on_search_text_trigram                    (translate(lower((((COALESCE(title, ''::character varying))::text || ' '::text) || COALESCE(description, ''::text))), 'أإآٱةىًٌٍَُِّْـ'::text, 'ااااهي'::text) gin_trgm_ops) USING gin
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
# rented   -> a rent listing the owner closed as rented (اتأجر); they can put it back on the market
# expired  -> closed when expires_at passed; the owner can renew it
#
# Real estate listings (a sub-type of عقارات وأراضي, ListingCategory#real_estate?) also carry the
# deal (sale / rent), the advertiser, the price unit, an area or حوض name (`location_area`, never an
# address) and the sub-type's attributes in `specs`, validated against the category's definitions
# (ListingAttributeDefinition). `area_m2` and `total_price` are worked out from them on save, for
# filters and sorting; outside real estate total_price is the price.
class Listing < ApplicationRecord
  acts_as_paranoid
  include Favoritable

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
  # The whole price for filters and sorting. Outside real estate it reads `price`, not
  # `total_price`: the previous release did not write total_price, and its pod keeps serving after
  # the backfill in AddRealEstateToMarketplace, so those rows can be missing or stale.
  WHOLE_PRICE_SQL = "COALESCE(CASE WHEN listings.deal_type IS NULL THEN listings.price ELSE listings.total_price END, 0)"
  # Reports since the last approval that send an active listing back to review.
  REPORTS_TO_REVIEW = 3

  # Arabic spellings people mix up, folded the same way on both sides of a search: أ إ آ ٱ -> ا,
  # ة -> ه, ى -> ي, and the diacritics and tatweel dropped. "تلاجه" finds "تلاجة".
  SEARCH_FOLD_FROM = ArabicText::FOLD_FROM
  SEARCH_FOLD_TO = ArabicText::FOLD_TO
  SEARCH_DROP = ArabicText::DROP
  # Matches the expression index index_listings_on_search_text_trigram. translate() drops the
  # characters it has no replacement for.
  # The title is optional, hence the COALESCE (a NULL would blank the whole text).
  SEARCH_TEXT = "translate(lower((COALESCE(listings.title, ''::character varying)::text || ' '::text) || " \
                "COALESCE(listings.description, ''::text)), " \
                "'#{SEARCH_FOLD_FROM}#{SEARCH_DROP}'::text, '#{SEARCH_FOLD_TO}'::text)".freeze

  enum :status, { pending: 0, active: 1, rejected: 2, sold: 3, expired: 4, rented: 5 }, default: :pending, validate: true
  enum :price_type, { fixed: 0, negotiable: 1, free: 2 }, prefix: :price, validate: true
  # Prefixed: an unprefixed `new` would define Listing.new as a scope. Real estate has none.
  enum :condition, { new: 0, like_new: 1, used: 2 }, prefix: true, validate: { allow_nil: true }
  enum :deal_type, { sale: 0, rent: 1 }, prefix: :for, validate: { allow_nil: true }
  enum :rent_period, { monthly: 0, yearly: 1, season: 2 }, prefix: :rent, validate: { allow_nil: true }
  enum :advertiser_type, { owner: 0, broker: 1 }, prefix: :advertised_by, validate: { allow_nil: true }
  enum :price_unit, { total: 0, per_m2: 1, per_qirat: 2, per_feddan_year: 3, per_month: 4 }, prefix: :priced, validate: { allow_nil: true }
  REAL_ESTATE_FIELDS = %w[ deal_type rent_period advertiser_type price_unit location_area ].freeze
  # What the listing serializers read, for lists: the category (and its parent and definitions,
  # for real_estate? and the facts' labels) and the photos.
  SERIALIZER_INCLUDES = [ { category: [ :attribute_definitions, { parent: :attribute_definitions } ] },
                          { images: { file_attachment: :blob } } ].freeze

  belongs_to :owner, class_name: "User", inverse_of: :listings, with_deleted: true
  belongs_to :category, class_name: "ListingCategory", inverse_of: :listings
  belongs_to :reviewed_by, class_name: "User", optional: true, with_deleted: true

  # A soft delete runs these too (acts_as_paranoid runs the destroy callbacks): the photos go,
  # and the listing leaves everyone's favorites. Reports stay for moderation; the database
  # removes them only when the row itself is deleted.
  has_many :images, -> { order(:position, :id) }, class_name: "ListingImage", inverse_of: :listing,
                    dependent: :destroy, autosave: true, validate: false
  has_many :reports, class_name: "ListingReport", inverse_of: :listing, dependent: nil

  normalizes :title, with: ->(title) { title.strip.presence }
  normalizes :description, :location_note, :location_area, with: ->(text) { text.strip.presence }

  # What the market shows. Read public listings through this scope, so the rule stays in one place.
  scope :visible, -> { active.where(expires_at: Time.current..) }
  scope :without_real_estate, -> { where.not(category_id: ListingCategory.real_estate.select(:id)) }
  scope :latest_first, -> { order(created_at: :desc, id: :desc) }
  # Every word of the term, anywhere in the title or description.
  scope :search, ->(term) {
    fold_search(term).split.uniq.inject(all) do |scope, word|
      scope.where("#{SEARCH_TEXT} LIKE ?", "%#{sanitize_sql_like(word)}%")
    end
  }

  # The title is optional, but a listing must say what it is in one of the two.
  validates :title, length: { in: 3..80 }, allow_nil: true
  validates :description, length: { maximum: 1000 }
  validates :description, presence: { message: :required_without_title }, if: -> { title.nil? }
  validates :location_note, length: { maximum: 100 }
  validates :location_area, length: { maximum: 60 }
  validates :condition, presence: true, unless: :real_estate?
  # The database enforces the same rule (listings_price_matches_price_type).
  validates :price, absence: true, if: :price_free?
  validates :price, presence: true,
                    numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_PRICE },
                    unless: :price_free?
  validate :images_are_valid, if: :images_changing?
  validate :category_is_active, if: -> { category && will_save_change_to_category_id? }
  validate :category_is_a_sub_type, if: -> { category && will_save_change_to_category_id? }
  validate :real_estate_fields_are_valid
  validate :specs_are_valid

  before_validation :fill_real_estate_defaults
  before_save :compute_area_and_total

  def real_estate? = category&.real_estate? || false
  def sub_type = category&.sub_type

  # How long an approval or a renewal keeps it in the market: 60 days for real estate, else 30
  # (config/marketplace.yml).
  def duration = category ? category.listing_duration : DURATION
  def max_images = category ? category.max_images : MAX_IMAGES

  # The attribute values from a request, merged over the stored ones at once (a blank value
  # removes one), each cast and checked against the category's definitions (RealEstate::Specs).
  # Assign the category and deal first. Unknown keys and bad values become validation errors on
  # "attributes.<key>", in Arabic.
  def attributes_input=(values)
    input = (values.respond_to?(:to_unsafe_h) ? values.to_unsafe_h : values.to_h).stringify_keys
    result = RealEstate::Specs.validate(definitions: attribute_definitions, stored: specs, input:, deal_type:)
    self.specs = result.specs
    @spec_errors = result.errors
  end

  def attribute_definitions = category ? category.attribute_definitions_with_parent : []

  # The land area in سهم (farm land), or nil.
  def area_sahm = specs["area_sahm"]

  # Every unit for land ("١٢ قيراط", "٠٫٥ فدان", "٢٨٨ سهم", "≈ ٢٬١٠٠ م²"), the m² for the other
  # sub-types (["١٢٠ م²"]), empty outside real estate.
  def area_display
    return [] unless real_estate?
    return RealEstate::Area.land_display(sahm: area_sahm) if area_sahm
    return RealEstate::Area.land_display(m2: area_m2) if sub_type == "building_plot" && area_m2
    return [ RealEstate::Facts.area_m2(area_m2) ] if area_m2

    []
  end

  def facts = real_estate? ? RealEstate::Facts.for(sub_type:, specs:, definitions: attribute_definitions) : []

  # The filled-in attributes as the details page lists them: [{ key, label, value, text }].
  def attribute_rows
    attribute_definitions.filter_map do |definition|
      value = specs[definition.key]
      next if value.nil? || value == [] || value == ""

      { key: definition.key, label: definition.label_ar, value:, text: RealEstate::Specs.text(definition, value) }
    end
  end

  def self.fold_search(text)
    ArabicText.fold(text)
  end

  # The price as the apps print it: "٤٬٥٠٠ ج", "٤٬٥٠٠ ج · قابل للتفاوض", "ببلاش".
  # The title, or the start of the description when there is none: for Slack, notifications and
  # the dashboard.
  def display_title(length = 60)
    title.presence || description.to_s.squish.truncate(length)
  end

  def price_text
    if real_estate?
      return RealEstate::Pricing.text(price:, price_type:, price_unit:, total: total_price, rent_period:)
    end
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
    errors.add(:images, I18n.t("errors.api.too_many_images", count: max_images)) if kept.size > max_images
    kept.select(&:new_record?).reject(&:valid?).each do |image|
      image.errors[:file].each { |message| errors.add(:images, message) }
    end
  end

  def category_is_active
    errors.add(:category, :inclusion) unless category.active?
  end

  # عقارات وأراضي itself takes no listings: the app asks for the kind of property first.
  def category_is_a_sub_type
    errors.add(:category, I18n.t("listing_attributes.errors.pick_sub_type")) if category.parent_category?
  end

  # A deal and its period, the advertiser and a priced unit are what real estate needs; other
  # categories take none of them.
  def real_estate_fields_are_valid
    unless real_estate?
      REAL_ESTATE_FIELDS.each { |field| errors.add(field, I18n.t("listing_attributes.errors.not_for_category")) if self[field].present? }
      return
    end

    errors.add(:deal_type, I18n.t("listing_attributes.errors.required_field", label: "نوع العرض")) if deal_type.nil?
    errors.add(:advertiser_type, I18n.t("listing_attributes.errors.required_field", label: "المعلن")) if advertiser_type.nil?
    errors.add(:price, I18n.t("listing_attributes.errors.price_required")) if price_free?
    if for_rent? && priced_total? && rent_period.nil?
      errors.add(:rent_period, I18n.t("listing_attributes.errors.required_field", label: "مدة الإيجار"))
    end
    errors.add(:rent_period, I18n.t("listing_attributes.errors.rent_only")) if for_sale? && rent_period
    return if deal_type.nil?

    allowed = category.price_units.fetch(deal_type, [])
    if price_unit.nil?
      errors.add(:price_unit, I18n.t("listing_attributes.errors.required_field", label: "السعر بالـ"))
    elsif allowed.exclude?(price_unit)
      errors.add(:price_unit, I18n.t("listing_attributes.errors.price_unit", units: allowed.map { I18n.t("enums.listing.price_unit.#{_1}") }.join("، ")))
    end
  end

  # The errors from the last input, and again the whole set when the category or the deal changed
  # (a field may no longer apply, or a new one be required).
  def specs_are_valid
    found = (@spec_errors || {}).dup
    if new_record? || will_save_change_to_category_id? || will_save_change_to_deal_type? || will_save_change_to_specs?
      result = RealEstate::Specs.validate(definitions: attribute_definitions, stored: specs, input: {}, deal_type:)
      self.specs = result.specs
      found = result.errors.merge(found)
    end
    found.each { |key, message| errors.add(:"attributes.#{key}", message) }
  end

  # A month's or a year's rent says its own period; a sale has none to fill.
  def fill_real_estate_defaults
    return unless real_estate? && for_rent?

    self.rent_period = "monthly" if priced_per_month?
    self.rent_period = "yearly" if priced_per_feddan_year?
  end

  def compute_area_and_total
    self.area_m2 = if area_sahm then RealEstate::Area.sahm_to_m2(area_sahm)
    elsif specs["area_m2"] then specs["area_m2"]
    end
    self.total_price = real_estate? ? RealEstate::Pricing.total(price:, price_unit:, area_m2:, sahm: area_sahm) : price
  end
end
