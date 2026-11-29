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
FactoryBot.define do
  factory :feature_flag do
    sequence(:key) { |n| "feature_#{n}" }
    enabled { false }
  end
end
