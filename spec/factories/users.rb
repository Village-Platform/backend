# == Schema Information
#
# Table name: users
#
#  id              :bigint           not null, primary key
#  deleted_at      :datetime
#  email           :string
#  name            :string           not null
#  password_digest :string           not null
#  phone           :string           not null
#  role            :integer          default("user"), not null
#  token_version   :integer          default(0), not null
#  verified        :boolean          default(FALSE), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#
# Indexes
#
#  index_users_on_email          (email) UNIQUE WHERE (email IS NOT NULL)
#  index_users_on_email_trigram  (lower((email)::text) gin_trgm_ops) USING gin
#  index_users_on_name_trigram   (lower((name)::text) gin_trgm_ops) USING gin
#  index_users_on_phone          (phone) UNIQUE
#  index_users_on_phone_trigram  (lower((phone)::text) gin_trgm_ops) USING gin
#  index_users_on_role           (role)
#
FactoryBot.define do
  factory :user do
    sequence(:name) { |n| "User #{n}" }
    sequence(:phone) { |n| format("010%08d", n) }
    password { "password123" }
    role { :user }

    trait(:firm_admin)  { role { :firm_admin } }
    trait(:admin)       { role { :admin } }
    trait(:super_admin) { role { :super_admin } }

    # Firm admin with a current (approved, not expired) subscription.
    trait :subscribed do
      role { :firm_admin }
      after(:create) { |user| create(:subscription, :current, user:) }
    end
  end
end
