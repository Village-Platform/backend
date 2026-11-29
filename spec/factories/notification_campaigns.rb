# == Schema Information
#
# Table name: notification_campaigns
#
#  id               :bigint           not null, primary key
#  body             :text             not null
#  fcm_message_name :string
#  last_error       :text
#  recipients_count :integer
#  scheduled_at     :datetime         not null
#  screen           :string           default("none"), not null
#  sent_at          :datetime
#  status           :integer          default("scheduled"), not null
#  title            :string           not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  article_id       :bigint
#  created_by_id    :bigint
#  target_id        :bigint
#
# Indexes
#
#  index_notification_campaigns_on_article_id               (article_id) UNIQUE WHERE (article_id IS NOT NULL)
#  index_notification_campaigns_on_created_by_id            (created_by_id)
#  index_notification_campaigns_on_status_and_scheduled_at  (status,scheduled_at)
#
# Foreign Keys
#
#  fk_rails_...  (article_id => articles.id)
#  fk_rails_...  (created_by_id => users.id)
#
FactoryBot.define do
  factory :notification_campaign do
    title { "عرض جديد" }
    body { "تفاصيل العرض" }
    screen { "none" }
    scheduled_at { Time.current }
    topics { [ association(:topic, :listed) ] }
  end
end
