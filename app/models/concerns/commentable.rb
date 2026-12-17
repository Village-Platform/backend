# A model people can comment on (Comment). Include it, add the class name to
# Comment::COMMENTABLE_TYPES, give the table a `comments_count` integer (default 0, not null),
# a `comment?` in its policy, and `concerns: :commentable` on its route.
module Commentable
  extend ActiveSupport::Concern

  included do
    # Comments are soft-deleted with their parent (acts_as_paranoid runs the destroy callbacks)
    # and removed for good with a hard delete (destroy_fully!), so none is left behind.
    has_many :comments, as: :commentable, inverse_of: :commentable, dependent: :destroy
  end
end
