# == Schema Information
#
# Table name: campaign_topics
#
#  id                       :bigint           not null, primary key
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  notification_campaign_id :bigint           not null
#  topic_id                 :bigint           not null
#
# Indexes
#
#  index_campaign_topics_on_notification_campaign_id_and_topic_id  (notification_campaign_id,topic_id) UNIQUE
#  index_campaign_topics_on_topic_id                               (topic_id)
#
# Foreign Keys
#
#  fk_rails_...  (notification_campaign_id => notification_campaigns.id) ON DELETE => cascade
#  fk_rails_...  (topic_id => topics.id)
#

class CampaignTopic < ApplicationRecord
  belongs_to :notification_campaign
  belongs_to :topic
end
