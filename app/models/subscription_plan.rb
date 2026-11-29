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
class SubscriptionPlan < ApplicationRecord
  ransack_tiers public: %w[ id name description price_cents duration_days max_firms position active ],
                admin: %w[ created_at updated_at price_egp ],
                admin_associations: %w[ subscriptions ]

  # Money is stored in piasters; filtering in pounds stops "500" meaning 5 EGP.
  ransacker :price_egp do
    Arel.sql("(subscription_plans.price_cents / 100.0)")
  end

  has_many :subscriptions, dependent: :restrict_with_error

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, :id) }

  validates :name, presence: true, uniqueness: { case_sensitive: false }, length: { maximum: 100 }
  validates :price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :duration_days, numericality: { only_integer: true, greater_than: 0 }
  validates :max_firms, numericality: { only_integer: true, greater_than: 0 }
end
