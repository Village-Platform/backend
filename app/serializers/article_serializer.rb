class ArticleSerializer
  # Expects :author and the attachments' blobs to be preloaded on collections.
  # `can` tells the apps which controls to show for `user` (nil = guest); the policy still decides.
  # `engagement` (Articles::Engagement) carries the reactions and favorites of a whole page; without
  # it they are loaded for this one article.
  def self.render(article, user: nil, engagement: nil)
    policy = ArticlePolicy.new(user, article)
    engagement ||= Articles::Engagement.load([ article ], user)
    reactions = engagement.reactions(article.id)
    {
      id: article.id,
      # Optional: "" when the author wrote none (the apps show the body instead). Never null: the
      # shipped Android app parses it as a non-null string.
      title: article.title.to_s,
      body: article.body,
      kind: article.kind,
      published_at: article.published_at,
      review_status: article.review_status,
      rejection_reason: article.rejection_reason,
      # id and name as before; avatar_url added for the feed (PublicUserSerializer).
      author: PublicUserSerializer.summary(article.author),
      attachments: article.attachments.map { AttachmentSerializer.render(_1) },
      # Counts per kind (like / love / pray), their total, and the user's own (null if none).
      reactions:,
      reactions_count: reactions.values.sum,
      my_reaction: engagement.my_reaction(article.id),
      comments_count: article.comments_count,
      is_favorite: engagement.favorite?(article.id),
      can: { update: policy.update?, destroy: policy.destroy?, review: policy.review?,
             favorite: policy.favorite?, react: policy.react?, comment: policy.comment? }
    }
  end
end
