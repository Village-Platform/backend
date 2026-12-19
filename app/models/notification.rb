# == Schema Information
#
# Table name: notifications
#
#  id          :bigint           not null, primary key
#  body        :text             not null
#  data        :jsonb            not null
#  dedupe_key  :string
#  kind        :integer          not null
#  read_at     :datetime
#  title       :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  campaign_id :bigint
#  device_id   :bigint
#  user_id     :bigint
#
# Indexes
#
#  index_notifications_on_campaign_id               (campaign_id)
#  index_notifications_on_dedupe_key                (dedupe_key) UNIQUE WHERE (dedupe_key IS NOT NULL)
#  index_notifications_on_device_id_and_created_at  (device_id,created_at) WHERE (device_id IS NOT NULL)
#  index_notifications_on_user_id_and_created_at    (user_id,created_at)
#  index_notifications_unread_by_user               (user_id) WHERE (read_at IS NULL)
#
# Foreign Keys
#
#  fk_rails_...  (campaign_id => notification_campaigns.id)
#  fk_rails_...  (device_id => devices.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id)
#
# Check Constraints
#
#  notifications_one_recipient  (num_nonnulls(user_id, device_id) = 1)
#

# In-app notification. Addressed to a user, or to a guest install (campaigns only); exactly one of
# the two, enforced by the database.
class Notification < ApplicationRecord
  # Public rows are the caller's own (policy scope).
  ransack_tiers public: %w[ id kind title body read_at created_at ],
                admin: %w[ user_id updated_at ],
                admin_associations: %w[ user ]

  # 0-3 were the subscription kinds (removed with subscriptions); don't reuse them.
  enum :kind, {
    system_announcement: 4,
    firm_submitted: 5,
    article_submitted: 6,
    firm_approved: 7,
    firm_rejected: 8,
    article_approved: 9,
    article_rejected: 10,
    listing_approved: 11,
    listing_rejected: 12,
    listing_expiring: 13,
    listing_expired: 14,
    food_order_status: 15,
    wanted_request_approved: 16,
    wanted_request_rejected: 17,
    saved_search_match: 18,
    saved_search_matches: 19
  }, validate: true

  belongs_to :user, optional: true
  belongs_to :device, optional: true
  belongs_to :campaign, class_name: "NotificationCampaign", optional: true

  scope :unread, -> { where(read_at: nil) }
  scope :latest_first, -> { order(created_at: :desc, id: :desc) }

  validates :title, :body, presence: true
  validate :one_recipient

  def read?
    read_at.present?
  end

  def mark_as_read!
    update!(read_at: Time.current) unless read?
  end

  private

  def one_recipient
    errors.add(:base, "must belong to a user or a device, not both") unless user_id.present? ^ device_id.present?
  end
end
