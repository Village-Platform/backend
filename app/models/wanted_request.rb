# == Schema Information
#
# Table name: wanted_requests
#
#  id               :bigint           not null, primary key
#  approved_at      :datetime
#  area_max_m2      :decimal(14, 2)
#  area_min_m2      :decimal(14, 2)
#  budget_max       :bigint
#  closed_at        :datetime
#  deal_type        :integer          not null
#  details          :text
#  expires_at       :datetime
#  rejection_reason :text
#  reviewed_at      :datetime
#  specs            :jsonb            not null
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
#  index_wanted_requests_active_on_expires_at                      (expires_at) WHERE (status = 1)
#  index_wanted_requests_on_category_id                            (category_id)
#  index_wanted_requests_on_owner_id_and_status                    (owner_id,status)
#  index_wanted_requests_on_status_and_category_id_and_created_at  (status,category_id,created_at)
#
# Foreign Keys
#
#  fk_rails_...  (category_id => listing_categories.id)
#  fk_rails_...  (owner_id => users.id)
#  fk_rails_...  (reviewed_by_id => users.id)
#
# What a resident is looking for in the real estate section (مطلوب): "مطلوب شقة إيجار لعريس".
# Reviewed like a listing (WantedRequests::Review), then shown to everyone for WantedRequest::DURATION.
# Another resident who has it taps "عندي اللي بيدوّر عليه" and gets the requester's contact.
#
# pending  -> submitted, waiting for review
# active   -> approved; shown until expires_at
# rejected -> refused with a reason
# closed   -> the requester found it or gave up; final
# expired  -> closed when expires_at passed (ListingExpiryJob)
#
# `category` is a real estate sub-type. Areas are stored in m² (sent in m² or قيراط); `specs` holds
# the sub-type's fields the requester cares about, checked like a listing's but none required.
class WantedRequest < ApplicationRecord
  DURATION = Listing::CONFIG.wanted_request_days.days
  MAX_OPEN = Listing::CONFIG.max_open_wanted_requests
  OPEN_STATUSES = %w[ pending active ].freeze
  # What WantedRequestSerializer reads (the facts' option labels), for lists.
  SERIALIZER_INCLUDES = [ { category: [ :attribute_definitions, { parent: :attribute_definitions } ] } ].freeze

  enum :status, { pending: 0, active: 1, rejected: 2, closed: 3, expired: 4 }, default: :pending, validate: true
  enum :deal_type, { buy: 0, rent: 1 }, prefix: :to, validate: true

  belongs_to :owner, class_name: "User", inverse_of: :wanted_requests, with_deleted: true
  belongs_to :category, class_name: "ListingCategory"
  belongs_to :reviewed_by, class_name: "User", optional: true, with_deleted: true

  normalizes :title, with: ->(title) { title.squish.presence }
  normalizes :details, with: ->(text) { text.strip.presence }

  scope :visible, -> { active.where(expires_at: Time.current..) }
  scope :latest_first, -> { order(created_at: :desc, id: :desc) }

  validates :title, presence: true, length: { in: 5..80 }
  validates :details, length: { maximum: 1000 }
  validates :budget_max, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 10_000_000_000 }, allow_nil: true
  validates :area_min_m2, :area_max_m2, numericality: { greater_than: 0 }, allow_nil: true
  validate :category_is_a_real_estate_sub_type
  validate :area_range
  validate :specs_are_valid

  # The sub-type's fields from a request, merged and checked like a listing's (RealEstate::Specs),
  # except that nothing is required: a requester says only what matters to them.
  def attributes_input=(values)
    input = (values.respond_to?(:to_unsafe_h) ? values.to_unsafe_h : values.to_h).stringify_keys
    result = RealEstate::Specs.validate(definitions: optional_definitions, stored: specs, input:, deal_type: listing_deal)
    self.specs = result.specs
    @spec_errors = result.errors
  end

  # The listing deal it looks for: buy -> sale.
  def listing_deal = to_buy? ? "sale" : (to_rent? ? "rent" : nil)

  def sub_type = category&.sub_type

  def display_title = title.to_s

  # What the card shows: the attributes asked for ("٣ أوض", "داخل الكردون"), the area range and
  # the budget, at most five.
  def facts
    definitions = category ? category.attribute_definitions_with_parent : []
    chips = RealEstate::Facts.for(sub_type:, specs:, definitions:)
    chips.unshift(area_text) if area_text
    chips << budget_text if budget_text
    chips.compact.uniq.first(RealEstate::Facts::MAX)
  end

  def area_text
    unit = ->(m2) { sub_type == "farm_land" ? "#{RealEstate::Format.decimal(RealEstate::Area.m2_to_qirat(m2), 1)} قيراط" : "#{RealEstate::Format.decimal(m2, 0)} م²" }
    if area_min_m2 && area_max_m2 then "من #{unit.(area_min_m2).split.first} لـ #{unit.(area_max_m2)}"
    elsif area_min_m2 then "#{unit.(area_min_m2)} أو أكتر"
    elsif area_max_m2 then "لحد #{unit.(area_max_m2)}"
    end
  end

  def budget_text
    return unless budget_max

    amount = RealEstate::Pricing.headline(budget_max)
    to_rent? ? "لحد #{amount} في الشهر" : "لحد #{amount}"
  end

  private

  def optional_definitions
    return [] unless category

    category.attribute_definitions_with_parent.map { |definition| definition.dup.tap { _1.required = false } }
  end

  def category_is_a_real_estate_sub_type
    return if category.nil? || (category.real_estate? && category.parent_id)

    errors.add(:category, I18n.t("listing_attributes.errors.pick_sub_type"))
  end

  def area_range
    return unless area_min_m2 && area_max_m2 && area_min_m2 > area_max_m2

    errors.add(:area_max_m2, I18n.t("listing_attributes.errors.area_range"))
  end

  def specs_are_valid
    (@spec_errors || {}).each { |key, message| errors.add(:"attributes.#{key}", message) }
  end
end
