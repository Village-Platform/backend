# == Schema Information
#
# Table name: devices
#
#  id              :bigint           not null, primary key
#  app_version     :string
#  last_seen_at    :datetime
#  locale          :string
#  platform        :string           default("android"), not null
#  token           :string           not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  installation_id :string           not null
#  user_id         :bigint
#
# Indexes
#
#  index_devices_on_installation_id  (installation_id) UNIQUE
#  index_devices_on_token            (token) UNIQUE
#  index_devices_on_user_id          (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id)
#

# An app install that can receive pushes. Guests have no user.
#
# "android" is the native app. "ios" and "web" are the web app (the PWA, web push through FCM): "ios"
# on an iPhone or iPad, "web" in any other browser (an Android phone's Chrome, a computer). The PWA
# registers through the mobile API like Android and joins topics, and app_version holds its release
# version (the GitHub release tag).
#
# "dashboard" is an admin dashboard browser (web push, Admin::PushDevicesController): it always
# belongs to an admin, gets only that admin's personal pushes and never joins topics, so campaigns
# stay with the apps. The mobile API accepts APP_PLATFORMS only.
class Device < ApplicationRecord
  PLATFORMS = %w[ android ios web dashboard ].freeze
  APP_PLATFORMS = %w[ android ios web ].freeze
  # The PWA's two names: one browser install may move between them (PWAs before "web" sent "ios").
  PWA_PLATFORMS = %w[ ios web ].freeze

  scope :app, -> { where(platform: APP_PLATFORMS) }

  belongs_to :user, optional: true
  has_many :topic_subscriptions, dependent: :delete_all
  # The guest inbox. Kept while the device is signed in (the app shows the user's inbox then) and
  # shown again after logout.
  has_many :notifications, dependent: :delete_all

  validates :installation_id, presence: true, length: { maximum: 200 }
  validates :token, presence: true, length: { maximum: 4096 }
  validates :platform, inclusion: { in: PLATFORMS }

  def dashboard? = platform == "dashboard"

  # Topics the device belongs to, directly or through its user. The everyone topic is implicit.
  def topics
    user_topics = TopicSubscription.where(user_id: user_id).select(:topic_id) if user_id
    scope = Topic.where(id: TopicSubscription.where(device_id: id).select(:topic_id))
    scope = scope.or(Topic.where(id: user_topics)) if user_topics
    scope.where(system: false)
  end

  def topic_keys
    [ Topic::EVERYONE_KEY, *topics.order(:key).pluck(:key) ]
  end
end
