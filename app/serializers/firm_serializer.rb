class FirmSerializer
  # Expects :category (and its icon attachment) and the attachments' blobs to be preloaded on collections.
  # `can` tells the apps which controls to show for `user` (nil = guest); the policy still decides.
  def self.render(firm, user: nil)
    policy = FirmPolicy.new(user, firm)
    {
      id: firm.id,
      name: firm.name,
      description: firm.description,
      phone: firm.phone,
      whatsapp: firm.whatsapp,
      facebook_url: firm.facebook_url,
      address: firm.address,
      latitude: firm.latitude&.to_f,
      longitude: firm.longitude&.to_f,
      working_hours: firm.working_hours,
      status: firm.status,
      rejection_reason: firm.rejection_reason,
      owner_id: firm.owner_id,
      # Public card for the owner (PublicUserSerializer), null for staff-owned entries (Firm#public_owner).
      owner: PublicUserSerializer.summary(firm.public_owner),
      category: { id: firm.category.id, name: firm.category.name, icon: firm.category.icon, icon_url: firm.category.icon_url },
      attachments: firm.attachments.map { AttachmentSerializer.render(_1) },
      created_at: firm.created_at,
      can: { update: policy.update?, destroy: policy.destroy?, moderate: policy.moderate?, review: policy.review? }
    }
  end
end
