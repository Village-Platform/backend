# A comment (GET /api/v1/<commentables>/:id/comments). Expects `user: { avatar_attachment: :blob }`
# to be preloaded on collections.
class CommentSerializer
  # `user` is the viewer (nil = guest), for `can`; the comment's writer is `author`.
  def self.render(comment, user: nil)
    policy = CommentPolicy.new(user, comment)
    {
      id: comment.id,
      commentable_type: comment.commentable_type.underscore, # "article"
      commentable_id: comment.commentable_id,
      body: comment.body,
      # Null for an account deleted since (shown as a removed user).
      author: PublicUserSerializer.summary(comment.user.deleted? ? nil : comment.user),
      created_at: comment.created_at,
      edited: comment.updated_at > comment.created_at + 1.second,
      can: { update: policy.update?, destroy: policy.destroy? }
    }
  end
end
