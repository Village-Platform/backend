# == Schema Information
#
# Table name: firms
#
#  id               :bigint           not null, primary key
#  address          :string
#  deleted_at       :datetime
#  description      :text
#  featured         :boolean          default(FALSE), not null
#  hours_note       :string
#  latitude         :decimal(10, 6)
#  longitude        :decimal(10, 6)
#  name             :string           not null
#  open_24h         :boolean          default(FALSE), not null
#  phone            :string
#  rejection_reason :text
#  reviewed_at      :datetime
#  status           :integer          default("pending"), not null
#  whatsapp         :string
#  working_hours    :string
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  category_id      :bigint           not null
#  owner_id         :bigint           not null
#  reviewed_by_id   :bigint
#
# Indexes
#
#  index_firms_on_address_trigram         (lower((address)::text) gin_trgm_ops) USING gin
#  index_firms_on_category_id_and_status  (category_id,status)
#  index_firms_on_featured                (featured) WHERE featured
#  index_firms_on_name_trigram            (lower((name)::text) gin_trgm_ops) USING gin
#  index_firms_on_owner_id                (owner_id)
#  index_firms_on_phone_trigram           (lower((phone)::text) gin_trgm_ops) USING gin
#  index_firms_on_phone_unique_live       (phone) UNIQUE WHERE (deleted_at IS NULL)
#  index_firms_on_search_name_trigram     (translate(lower((name)::text), 'أإآٱةىًٌٍَُِّْـ'::text, 'ااااهي'::text) gin_trgm_ops) USING gin
#  index_firms_on_status                  (status)
#
# Foreign Keys
#
#  fk_rails_...  (category_id => categories.id)
#  fk_rails_...  (owner_id => users.id)
#  fk_rails_...  (reviewed_by_id => users.id)
#
FactoryBot.define do
  factory :firm do
    category
    association :owner, factory: %i[user subscribed]
    sequence(:name) { |n| "Firm #{n}" }
    # Unique per firm (index_firms_on_phone_unique_live). 0122… stays clear of the 010… numbers specs type.
    sequence(:phone) { |n| format("0122%07d", n) }
    status { :active }

    trait(:pending) { status { :pending } }
    trait(:rejected) { status { :suspended }; rejection_reason { "Incomplete" } }
  end
end
