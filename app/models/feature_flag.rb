# == Schema Information
#
# Table name: feature_flags
#
#  id          :bigint           not null, primary key
#  description :text
#  enabled     :boolean          default(FALSE), not null
#  key         :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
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
    "food_ordering" => false # the Food Delivery tab (docs/food-ordering.md)
  }.freeze

  # Also the shape of the keys in config/feature_flags.yml (FeatureFlags::Rollout).
  KEY_FORMAT = /\A[a-z][a-z0-9_]*\z/

  # The apps look flags up by key, so renaming one would silently turn a feature off for them.
  attr_readonly :key

  scope :ordered, -> { order(:key) }

  validates :key, presence: true, uniqueness: true, length: { maximum: 50 },
                  format: { with: KEY_FORMAT }

  # The dashboard switches: { "some_flag" => false, ... }. The apps get FeatureFlags.resolve, which
  # also applies the rollout rules of config/feature_flags.yml.
  def self.to_h
    DEFAULTS.merge(pluck(:key, :enabled).to_h)
  end

  def self.enabled?(key)
    to_h.fetch(key.to_s, false)
  end
end
