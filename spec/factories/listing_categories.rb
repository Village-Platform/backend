FactoryBot.define do
  factory :listing_category do
    sequence(:name) { |n| "Listing category #{n}" }
    sequence(:position) { |n| n }
    icon { "other" }
    active { true }
  end
end
