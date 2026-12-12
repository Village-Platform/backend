# What anyone may see about a user: the public profile, the owner of a firm, the author of an
# article. Kept apart from UserSerializer (the signed-in user's own data) so a field added there,
# such as the phone or the role, can never reach strangers by accident. Allowlist: add fields here
# only if they are meant to be public.
class PublicUserSerializer
  # Short form, embedded in firms and articles. Expects the avatar to be preloaded on collections
  # (`owner: { avatar_attachment: :blob }`).
  def self.summary(user)
    return nil if user.nil?

    {
      id: user.id,
      name: user.name,
      # The verified badge, granted by super admins.
      verified: user.verified,
      avatar_url: (AttachmentSerializer.path(user.avatar) if user.avatar.attached?)
    }
  end

  # The profile page.
  def self.render(user)
    summary(user).merge(
      joined_at: user.created_at,
      firms_count: user.firms.visible.count,
      articles_count: user.articles.published.count
    )
  end
end
