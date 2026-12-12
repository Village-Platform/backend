class UserSerializer
  def self.render(user)
    {
      id: user.id,
      name: user.name,
      phone: user.phone,
      email: user.email,
      role: user.role,
      verified: user.verified,
      # null without a picture; the app shows the letter avatar then.
      avatar_url: (AttachmentSerializer.path(user.avatar) if user.avatar.attached?),
      created_at: user.created_at
    }
  end
end
