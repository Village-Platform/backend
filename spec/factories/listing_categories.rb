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
FactoryBot.define do
  factory :listing_category do
    sequence(:name) { |n| "Listing category #{n}" }
    sequence(:position) { |n| n }
    icon { "other" }
    active { true }
  end
end
