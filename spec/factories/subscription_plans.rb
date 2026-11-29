# == Schema Information
#
# Table name: subscription_plans
#
#  id            :bigint           not null, primary key
#  active        :boolean          default(TRUE), not null
#  description   :text
#  duration_days :integer          not null
#  max_firms     :integer          default(1), not null
#  name          :string           not null
#  position      :integer          default(0), not null
#  price_cents   :integer          not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#
# Indexes
#
#  index_subscription_plans_on_name          (name) UNIQUE
#  index_subscription_plans_on_name_trigram  (lower((name)::text) gin_trgm_ops) USING gin
#
# Check Constraints
#
#  subscription_plans_duration_positive   (duration_days > 0)
#  subscription_plans_max_firms_positive  (max_firms > 0)
#  subscription_plans_price_non_negative  (price_cents >= 0)
#
FactoryBot.define do
  factory :subscription_plan do
    sequence(:name) { |n| "Plan #{n}" }
    price_cents { 10_000 }
    duration_days { 30 }
    max_firms { 1 }
    active { true }
  end
end
