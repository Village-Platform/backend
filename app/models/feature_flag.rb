require "zlib"

# == Schema Information
#
# Table name: feature_flags
#
#  id             :bigint           not null, primary key
#  allowed_phones :text
#  description    :text
#  enabled        :boolean          default(FALSE), not null
#  for_everyone   :boolean          default(FALSE), not null
#  key            :string           not null
#  min_app_version :string
#  percent        :integer
#  platforms      :string           default([]), not null, is an Array
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#
# Indexes
#
#  index_feature_flags_on_key  (key) UNIQUE
#
# Check Constraints
#
#  feature_flags_key_format  (key::text ~ '^[a-z][a-z0-9_]*$'::text)
#
class FeatureFlag < ApplicationRecord
  # Flags the apps already read. A flag missing from the table is reported with this value, and a
  # client that cannot reach the API treats every flag as off: features fail closed.
  DEFAULTS = {
    # Food Delivery (docs/food-ordering.md). Browsing shows the tab, restaurants and menus; ordering
    # adds the cart, checkout and the user's orders. Versions before food_browsing read
    # food_ordering alone as "show the tab and allow ordering", so it must keep that meaning.
    "food_browsing" => false,
    "food_ordering" => false
  }.freeze

  KEY_FORMAT = /\A[a-z][a-z0-9_]*\z/

  # The apps look flags up by key, so renaming one would silently turn a feature off for them.
  attr_readonly :key

  scope :ordered, -> { order(:key) }

  before_validation :clean_allowed_phones
  validate :phones_are_valid

  before_validation :clean_limits
  validates :percent, numericality: { only_integer: true, in: 0..100 }, allow_nil: true
  validates :platforms, inclusion: { in: Device::PLATFORMS }
  validate :version_is_valid

  validates :key, presence: true, uniqueness: true, length: { maximum: 50 },
                  format: { with: KEY_FORMAT }

  # Phone numbers of the testers, one per line, each in PhoneNumber's one spelling.
  def phones
    allowed_phones.to_s.lines.filter_map { PhoneNumber.normalize(_1) }.uniq
  end

  # On for this caller when the switch is on, the caller meets the compatibility limits (minimum app
  # version, platforms) and is in the audience: everyone, a listed phone, or the sticky percent of
  # signed-in users. Anything the caller did not tell us (version, platform, user) fails closed.
  def on_for?(context)
    enabled? && compatible?(context) && (for_everyone? || listed?(context.user) || in_percent?(context.user))
  end

  private

  def compatible?(context)
    minimum = FeatureFlags::Context.parse_version(min_app_version) if min_app_version.present?
    return false if minimum && !(context.app_version && context.app_version >= minimum)

    platforms.empty? || platforms.include?(context.platform)
  end

  def listed?(user)
    user&.phone.present? && phones.include?(PhoneNumber.normalize(user.phone))
  end

  # crc32 of "key:user_id": a user keeps their bucket, so raising the percent only adds people, and
  # each flag picks a different slice.
  def in_percent?(user)
    percent.present? && user.present? && Zlib.crc32("#{key}:#{user.id}") % 100 < percent
  end

  def clean_limits
    self.min_app_version = min_app_version.to_s.strip.presence
    self.platforms = Array(platforms).map(&:to_s).compact_blank.uniq
  end

  def version_is_valid
    return if min_app_version.blank? || FeatureFlags::Context.parse_version(min_app_version)

    errors.add(:min_app_version, :invalid)
  end

  PHONE_FORMAT = /\A\+?\d{8,15}\z/

  # Saved as typed lines but in the normalized spelling, blanks and repeats dropped; a line that is
  # not a phone number is kept as typed so the form can show it back with the error.
  def clean_allowed_phones
    return if allowed_phones.nil?

    lines = allowed_phones.lines.map { PhoneNumber.normalize(_1) || _1.strip }.reject(&:blank?).uniq
    self.allowed_phones = lines.join("\n").presence
  end

  def phones_are_valid
    bad = allowed_phones.to_s.lines.map(&:strip).grep_v(PHONE_FORMAT)
    errors.add(:allowed_phones, :invalid_lines, lines: bad.join("، ")) if bad.any?
  end
end
