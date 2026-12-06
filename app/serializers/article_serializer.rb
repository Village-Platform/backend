class ArticleSerializer
  # Expects :author and the attachments' blobs to be preloaded on collections.
  # `can` tells the apps which controls to show for `user` (nil = guest); the policy still decides.
  def self.render(article, user: nil)
    policy = ArticlePolicy.new(user, article)
    {
      id: article.id,
      title: article.title,
      body: article.body,
      kind: article.kind,
      published_at: article.published_at,
      review_status: article.review_status,
      rejection_reason: article.rejection_reason,
      # id and name as before; avatar_url added for the feed (PublicUserSerializer).
      author: PublicUserSerializer.summary(article.author),
      attachments: article.attachments.map { AttachmentSerializer.render(_1) },
      can: { update: policy.update?, destroy: policy.destroy?, review: policy.review? }
    }
  end
end
