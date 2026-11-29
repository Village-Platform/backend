# == Schema Information
#
# Table name: topic_subscriptions
#
#  id         :bigint           not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  device_id  :bigint
#  topic_id   :bigint           not null
#  user_id    :bigint
#
# Indexes
#
#  index_topic_subscriptions_on_device_id               (device_id)
#  index_topic_subscriptions_on_topic_id_and_device_id  (topic_id,device_id) UNIQUE WHERE (device_id IS NOT NULL)
#  index_topic_subscriptions_on_topic_id_and_user_id    (topic_id,user_id) UNIQUE WHERE (user_id IS NOT NULL)
#  index_topic_subscriptions_on_user_id                 (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (device_id => devices.id) ON DELETE => cascade
#  fk_rails_...  (topic_id => topics.id)
#  fk_rails_...  (user_id => users.id)
#
# Check Constraints
#
#  topic_subscriptions_one_subscriber  (num_nonnulls(user_id, device_id) = 1)
#

# Exactly one of user / device (database check constraint).
class TopicSubscription < ApplicationRecord
  belongs_to :topic
  belongs_to :user, optional: true
  belongs_to :device, optional: true
end
