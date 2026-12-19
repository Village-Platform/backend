# == Schema Information
#
# Table name: listings
#
#  id               :bigint           not null, primary key
#  advertiser_type  :integer
#  approved_at      :datetime
#  area_m2          :decimal(14, 2)
#  condition        :integer
#  deal_type        :integer
#  deleted_at       :datetime
#  description      :text
#  expires_at       :datetime
#  flag_reason      :string
#  flagged_at       :datetime
#  is_inspected     :boolean          default(FALSE), not null
#  location_area    :string
#  location_note    :string
#  price            :integer
#  price_type       :integer          not null
#  price_unit       :integer
#  rejection_reason :text
#  rent_period      :integer
#  rented_at        :datetime
#  reviewed_at      :datetime
#  sold_at          :datetime
#  specs            :jsonb            not null
#  status           :integer          default("pending"), not null
#  title            :string
#  total_price      :bigint
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  category_id      :bigint           not null
#  owner_id         :bigint           not null
#  reviewed_by_id   :bigint
#
# Indexes
#
#  index_listings_active_on_category_and_total_price        (category_id,total_price) WHERE (status = 1)
#  index_listings_active_on_expires_at                      (expires_at) WHERE (status = 1)
#  index_listings_on_category_id                            (category_id)
#  index_listings_on_owner_id_and_status                    (owner_id,status)
#  index_listings_on_search_text_trigram                    (translate(lower((((COALESCE(title, ''::character varying))::text || ' '::text) || COALESCE(description, ''::text))), 'أإآٱةىًٌٍَُِّْـ'::text, 'ااااهي'::text) gin_trgm_ops) USING gin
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
      expires_at { MarketSettings.listing_duration.from_now }
    end

    trait(:rejected) { status { :rejected }; rejection_reason { "الصور مش واضحة" } }
    trait(:sold) { active; status { :sold }; sold_at { Time.current } }
    trait(:expired) { status { :expired }; approved_at { 31.days.ago }; expires_at { 1.day.ago } }

    # Real estate: a sub-type of عقارات وأراضي (RealEstate::Catalog, synced on first use), with
    # its required attributes filled. Override `specs` for others.
    trait :flat do
      category { RealEstate::Catalog.sync! && ListingCategory.find_by!(key: "flat") }
      condition { nil }
      deal_type { :rent }
      advertiser_type { :owner }
      price_unit { :per_month }
      price { 2500 }
      specs { { "papers_status" => "registered", "area_m2" => 120, "rooms" => 3, "furnishing" => "furnished" } }
    end

    trait :farm_land do
      category { RealEstate::Catalog.sync! && ListingCategory.find_by!(key: "farm_land") }
      condition { nil }
      deal_type { :sale }
      advertiser_type { :owner }
      price_unit { :per_qirat }
      price { 300_000 }
      specs { { "papers_status" => "registered", "area_sahm" => 288, "irrigation" => "canal" } }
    end

    trait :building_plot do
      category { RealEstate::Catalog.sync! && ListingCategory.find_by!(key: "building_plot") }
      condition { nil }
      deal_type { :sale }
      advertiser_type { :owner }
      price_unit { :total }
      price { 1_500_000 }
      specs { { "papers_status" => "registered", "area_m2" => 150, "inside_kordon" => "yes" } }
    end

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


  factory :listing_report do
    association :reporter, factory: :user
    association :listing, :active
    reason { :fraud }
  end
end
