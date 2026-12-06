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
