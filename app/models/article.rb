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
class Article < ApplicationRecord
  acts_as_paranoid
  include ImageAttachments
  include Commentable
  include Favoritable
  # `author` is admin-only: it leads to a User, and through it to a phone number. `author_id` is
  # public: every public response already shows author.id, and a profile lists its posts with it.
  ransack_tiers public: %w[ id title kind published_at author_id ],
                admin: %w[ body created_at updated_at deleted_at ],
                admin_associations: %w[ author ]

  enum :kind, { news: 0, article: 1, announcement: 2, deaths: 3 }, default: :news, validate: true
  # Review of an author's submission, beside published_at (when it goes live). Only an approved
  # article is ever public; authors who can publish directly create approved ones.
  enum :review_status, { pending: 0, approved: 1, rejected: 2 }, default: :approved, validate: true

  # Deleted accounts stay as tombstones that keep their articles (Users::DeleteAccount), so the
  # author must be found even when soft-deleted, like every other belongs_to reaching a User.
  belongs_to :author, class_name: "User", inverse_of: :articles, with_deleted: true
  belongs_to :reviewed_by, class_name: "User", optional: true, with_deleted: true
  # Pushed to this topic when the article goes live (Articles::SyncPushCampaign).
  belongs_to :notify_topic, class_name: "Topic", optional: true
  has_one :push_campaign, class_name: "NotificationCampaign", dependent: :nullify
  has_many :reactions, class_name: "ArticleReaction", inverse_of: :article, dependent: nil

  scope :published, -> { approved.where(published_at: ..Time.current) }
  scope :latest_first, -> { order(published_at: :desc, id: :desc) }

  # The title is optional: the apps and notifications fall back to the body (#display_title).
  normalizes :title, with: ->(title) { title.strip.presence }
  validates :title, length: { maximum: 200 }
  validates :body, presence: true

  # The title, or the start of the body when there is none: for push texts, Slack and the dashboard.
  def display_title(length = 60)
    title.presence || body.to_s.squish.truncate(length)
  end

  def published?
    approved? && published_at.present? && published_at <= Time.current
  end

  def self.ransackable_scopes(auth_object = nil)
    %w[ published ]
  end
end
