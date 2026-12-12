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
FactoryBot.define do
  factory :listing do
    association :owner, factory: :user
    association :category, factory: :listing_category
    sequence(:title) { |n| "Listing #{n}" }
    price { 1500 }
    price_type { :fixed }
    condition { :used }
    status { :pending }

    trait(:free) { price { nil }; price_type { :free } }

    trait :active do
      status { :active }
      approved_at { Time.current }
      expires_at { Listing::DURATION.from_now }
    end

    trait(:rejected) { status { :rejected }; rejection_reason { "الصور مش واضحة" } }
    trait(:sold) { active; status { :sold }; sold_at { Time.current } }
    trait(:expired) { status { :expired }; approved_at { 31.days.ago }; expires_at { 1.day.ago } }

    # Photos, in order (the first is the cover). A listing needs at least one to be valid.
    transient { images_count { 1 } }
    after(:build) do |listing, context|
      context.images_count.times do |position|
        listing.images.build(position:, file: Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/receipt.png"), "image/png"))
      end
    end
  end

  factory :listing_image do
    listing
    sequence(:position) { |n| n }
    file { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/receipt.png"), "image/png") }
  end

  factory :listing_favorite do
    user
    association :listing, :active
  end

  factory :listing_report do
    association :reporter, factory: :user
    association :listing, :active
    reason { :fraud }
  end
end
