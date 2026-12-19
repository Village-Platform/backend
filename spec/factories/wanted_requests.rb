# == Schema Information
#
# Table name: wanted_requests
#
#  id               :bigint           not null, primary key
#  approved_at      :datetime
#  area_max_m2      :decimal(14, 2)
#  area_min_m2      :decimal(14, 2)
#  budget_max       :bigint
#  closed_at        :datetime
#  deal_type        :integer          not null
#  details          :text
#  expires_at       :datetime
#  rejection_reason :text
#  reviewed_at      :datetime
#  specs            :jsonb            not null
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
#  index_wanted_requests_active_on_expires_at                      (expires_at) WHERE (status = 1)
#  index_wanted_requests_on_category_id                            (category_id)
#  index_wanted_requests_on_owner_id_and_status                    (owner_id,status)
#  index_wanted_requests_on_status_and_category_id_and_created_at  (status,category_id,created_at)
#
# Foreign Keys
#
#  fk_rails_...  (category_id => listing_categories.id)
#  fk_rails_...  (owner_id => users.id)
#  fk_rails_...  (reviewed_by_id => users.id)
#
FactoryBot.define do
  factory :wanted_request do
    association :owner, factory: :user
    category { RealEstate::Catalog.sync! && ListingCategory.find_by!(key: "flat") }
    deal_type { :rent }
    sequence(:title) { |n| "مطلوب شقة رقم #{n}" }
    status { :pending }

    trait :active do
      status { :active }
      approved_at { Time.current }
      expires_at { MarketSettings.wanted_request_duration.from_now }
    end
  end
end
