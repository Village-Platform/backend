# == Schema Information
#
# Table name: listing_attribute_definitions
#
#  id           :bigint           not null, primary key
#  deal_type    :integer
#  integer_only :boolean          default(TRUE), not null
#  key          :string           not null
#  label_ar     :string           not null
#  max_value    :decimal(14, 2)
#  min_value    :decimal(14, 2)
#  options      :jsonb            not null
#  required     :boolean          default(FALSE), not null
#  sort_order   :integer          default(0), not null
#  unit         :string
#  value_type   :string           not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  category_id  :bigint           not null
#
# Indexes
#
#  index_listing_attribute_definitions_on_category_id_and_key  (category_id,key) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (category_id => listing_categories.id) ON DELETE => cascade
#
# Check Constraints
#
#  listing_attribute_definitions_value_type  (value_type::text = ANY (ARRAY['number'::character varying, 'enum'::character varying, 'multi_enum'::character varying, 'text'::character varying, 'bool'::character varying]::text[]))
#
# One field a listing category asks for (عدد الأوض, الري, …). A sub-type's fields are its own plus
# its parent's (ListingCategory#attribute_definitions_with_parent). The apps build the listing form
# from these (GET /api/v1/listing_categories/:id/attributes), and Listing validates its `specs`
# against them.
#
# value_type: number (min_value..max_value, whole unless integer_only is false), enum (one of
# `options`), multi_enum (several), text (up to max_value characters), bool. `options` is a list of
# { "value", "label" }: values are the API contract, labels are Arabic. `deal_type` limits a field to
# sale or rent listings (the deposit is rent only).
class ListingAttributeDefinition < ApplicationRecord
  VALUE_TYPES = %w[ number enum multi_enum text bool ].freeze
  TRUE_VALUES = [ true, "true", "1", 1, "yes" ].freeze
  FALSE_VALUES = [ false, "false", "0", 0, "no" ].freeze

  enum :deal_type, { sale: 0, rent: 1 }, prefix: :only_for

  belongs_to :category, class_name: "ListingCategory", inverse_of: :attribute_definitions

  scope :ordered, -> { order(:sort_order, :id) }

  validates :key, presence: true, format: { with: /\A[a-z][a-z0-9_]*\z/ }, uniqueness: { scope: :category_id }
  validates :value_type, inclusion: { in: VALUE_TYPES }
  validates :label_ar, presence: true

  def option_values = options.map { _1["value"] }
  def option_label(value) = options.find { _1["value"] == value.to_s }&.fetch("label", nil)

  # The value cast to its stored form ([value, nil]), or the Arabic error for it ([nil, message]).
  # Strings are accepted for every type, since the listing form is multipart.
  def cast(raw)
    case value_type
    when "number" then cast_number(raw)
    when "enum" then option_values.include?(raw.to_s) ? [ raw.to_s, nil ] : [ nil, error(:choice) ]
    when "multi_enum" then cast_multi(raw)
    when "text" then cast_text(raw)
    when "bool" then cast_bool(raw)
    end
  end

  def blank_value?(raw) = raw.nil? || (raw.is_a?(Array) ? raw.compact_blank.empty? : raw.to_s.strip.empty?)

  def error(kind, **values)
    I18n.t("listing_attributes.errors.#{kind}", label: label_ar, **values)
  end

  def as_json(*)
    { key:, type: value_type, label: label_ar, unit:, required:, sort_order:,
      options: value_type.end_with?("enum") ? options : nil,
      min: value_type == "number" ? min_value&.to_f : nil,
      max: %w[ number text ].include?(value_type) ? max_value&.to_f : nil,
      integer: value_type == "number" ? integer_only : nil,
      deal_type: }
  end

  private

  def cast_number(raw)
    number = BigDecimal(ArabicText.latin_digits(raw.to_s).strip)
    whole = number.frac.zero?
    if (integer_only && !whole) || (min_value && number < min_value) || (max_value && number > max_value)
      return [ nil, error(integer_only ? :whole_number : :number, min: Limits.digits(min_value), max: Limits.digits(max_value)) ]
    end

    [ whole ? number.to_i : number.to_f, nil ]
  rescue ArgumentError, TypeError
    [ nil, error(integer_only ? :whole_number : :number, min: Limits.digits(min_value), max: Limits.digits(max_value)) ]
  end

  def cast_multi(raw)
    values = (raw.is_a?(Array) ? raw : raw.to_s.split(",")).map { _1.to_s.strip }.compact_blank.uniq
    return [ nil, error(:choices) ] unless values.all? { option_values.include?(_1) }

    [ option_values & values, nil ] # in the options' order
  end

  def cast_text(raw)
    text = raw.to_s.squish
    max = (max_value || 200).to_i
    text.length > max ? [ nil, error(:text, max: ArabicText.digits(max)) ] : [ text, nil ]
  end

  def cast_bool(raw)
    return [ true, nil ] if TRUE_VALUES.include?(raw)
    return [ false, nil ] if FALSE_VALUES.include?(raw)

    [ nil, error(:bool) ]
  end

  # Arabic digits for the limits in messages, without ".0".
  module Limits
    def self.digits(value) = value.nil? ? "" : RealEstate::Format.decimal(value, 2)
  end
end
