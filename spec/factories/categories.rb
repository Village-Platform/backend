# == Schema Information
#
# Table name: categories
#
#  id          :bigint           not null, primary key
#  active      :boolean          default(TRUE), not null
#  description :text
#  icon        :string
#  name        :string           not null
#  position    :integer          default(0), not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#
# Indexes
#
#  index_categories_on_active_and_position  (active,position)
#  index_categories_on_name                 (name) UNIQUE
#  index_categories_on_name_trigram         (lower((name)::text) gin_trgm_ops) USING gin
#
FactoryBot.define do
  factory :category do
    sequence(:name) { |n| "Category #{n}" }
    sequence(:position) { |n| n }
    active { true }
  end
end
