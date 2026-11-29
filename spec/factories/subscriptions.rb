# == Schema Information
#
# Table name: subscriptions
#
#  id                    :bigint           not null, primary key
#  amount_cents          :integer          not null
#  ends_at               :datetime
#  notes                 :text
#  payer_phone           :string
#  payment_method        :integer          not null
#  rejection_reason      :text
#  reviewed_at           :datetime
#  starts_at             :datetime
#  status                :integer          default("pending"), not null
#  transaction_reference :string           not null
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  reviewed_by_id        :bigint
#  subscription_plan_id  :bigint           not null
#  user_id               :bigint           not null
#
# Indexes
#
#  index_subscriptions_on_payer_phone_trigram             (lower((payer_phone)::text) gin_trgm_ops) USING gin
#  index_subscriptions_on_payment_reference               (payment_method,transaction_reference) UNIQUE
#  index_subscriptions_on_reviewed_by_id                  (reviewed_by_id)
#  index_subscriptions_on_status_and_ends_at              (status,ends_at)
#  index_subscriptions_on_subscription_plan_id            (subscription_plan_id)
#  index_subscriptions_on_transaction_reference_trigram   (lower((transaction_reference)::text) gin_trgm_ops) USING gin
#  index_subscriptions_on_user_id_and_status_and_ends_at  (user_id,status,ends_at)
#  index_subscriptions_one_pending_per_user               (user_id) UNIQUE WHERE (status = 0)
#
# Foreign Keys
#
#  fk_rails_...  (reviewed_by_id => users.id)
#  fk_rails_...  (subscription_plan_id => subscription_plans.id)
#  fk_rails_...  (user_id => users.id)
#
FactoryBot.define do
  factory :subscription do
    user
    subscription_plan
    payment_method { :instapay }
    sequence(:transaction_reference) { |n| "TX#{n.to_s.rjust(8, '0')}" }

    trait :current do
      status { :active }
      starts_at { 1.day.ago }
      ends_at { 29.days.from_now }
    end

    trait :expired do
      status { :active }
      starts_at { 40.days.ago }
      ends_at { 10.days.ago }
    end
  end
end
