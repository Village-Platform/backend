# == Schema Information
#
# Table name: articles
#
#  id               :bigint           not null, primary key
#  body             :text             not null
#  comments_count   :integer          default(0), not null
#  deleted_at       :datetime
#  kind             :integer          default("news"), not null
#  published_at     :datetime
#  rejection_reason :text
#  review_status    :integer          default("approved"), not null
#  reviewed_at      :datetime
#  source_url       :string
#  title            :string
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  author_id        :bigint           not null
#  external_id      :string
#  notify_topic_id  :bigint
#  reviewed_by_id   :bigint
#
# Indexes
#
#  index_articles_on_author_id              (author_id)
#  index_articles_on_external_id            (external_id) UNIQUE WHERE (external_id IS NOT NULL)
#  index_articles_on_kind_and_published_at  (kind,published_at)
#  index_articles_on_notify_topic_id        (notify_topic_id)
#  index_articles_on_published_at           (published_at)
#  index_articles_on_title_trigram          (lower((title)::text) gin_trgm_ops) USING gin
#  index_articles_pending_review            (created_at) WHERE (review_status = 0)
#
# Foreign Keys
#
#  fk_rails_...  (author_id => users.id)
#  fk_rails_...  (notify_topic_id => topics.id) ON DELETE => nullify
#  fk_rails_...  (reviewed_by_id => users.id)
#
FactoryBot.define do
  factory :article do
    association :author, factory: %i[user super_admin]
    sequence(:title) { |n| "Article #{n}" }
    body { "Body" }
    kind { :news }
    published_at { 1.hour.ago }

    trait(:draft) { published_at { nil } }
    trait(:pending) { review_status { :pending } }
    trait(:rejected) { review_status { :rejected }; rejection_reason { "Incomplete" } }
  end
end
