# A comment on any Commentable model (articles for now). Flat (no replies), live as soon as it is
# written, soft-deleted. The parent's `comments_count` counts the live ones.
class Comment < ApplicationRecord
  MAX_LENGTH = 1000
  # The models that accept comments; a type outside this list is refused.
  COMMENTABLE_TYPES = %w[ Article ].freeze

  acts_as_paranoid

  belongs_to :commentable, polymorphic: true, counter_cache: :comments_count
  # Deleted accounts stay as tombstones (Users::DeleteAccount), so the author is found even then.
  belongs_to :user, with_deleted: true, inverse_of: :comments

  normalizes :body, with: ->(body) { body.strip }
  validates :commentable_type, inclusion: { in: COMMENTABLE_TYPES }
  validates :body, presence: true, length: { maximum: MAX_LENGTH }

  scope :oldest_first, -> { order(:created_at, :id) }
end
