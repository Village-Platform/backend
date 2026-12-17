class FirmSerializer
  # Expects :category (and its icon attachment), :hours and the attachments' blobs to be preloaded on collections.
  # `latitude` / `longitude` are the map location (null without one). `is_open_now` is null when the
  # firm has no structured hours; `working_hours` stays the old free text.
  # `can` tells the apps which controls to show for `user` (nil = guest); the policy still decides.
  # `favorite_ids` is the set of firm ids the user saved, read once per page (Favorite.ids_for);
  # without it, it is looked up for this one firm.
  def self.render(firm, user: nil, at: Time.current, favorite_ids: nil, advertised_ids: nil)
    policy = FirmPolicy.new(user, firm)
    favorite_ids ||= Favorite.ids_for(user, [ firm ])
    opening = Firms::OpeningHours.status(firm, at:)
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
      is_open_now: opening.open,
      status_text: opening.text,
      is_24h: firm.open_24h,
      hours_note: firm.hours_note,
      hours: firm.hours.map { |h| render_hour(h) },
      is_featured: firm.featured,
      # The green verified badge, granted by super admins.
      verified: firm.verified,
      # Shown first in its category as an ad (FirmsController#ads_first): the apps tag it «إعلان».
      advertised: advertised_ids&.include?(firm.id) || false,
      status: firm.status,
      rejection_reason: firm.rejection_reason,
      owner_id: firm.owner_id,
      # Public card for the owner (PublicUserSerializer), null for staff-owned entries (Firm#public_owner).
      owner: PublicUserSerializer.summary(firm.public_owner),
      category: { id: firm.category.id, name: firm.category.name, icon: firm.category.icon, icon_url: firm.category.icon_url },
      attachments: firm.attachments.map { AttachmentSerializer.render(_1) },
      created_at: firm.created_at,
      is_favorite: favorite_ids.include?(firm.id),
      can: { update: policy.update?, destroy: policy.destroy?, moderate: policy.moderate?, review: policy.review?,
             favorite: policy.favorite? }
    }
  end

  def self.render_hour(hour)
    return { day_of_week: hour.day_of_week, is_closed: true, opens_at: nil, closes_at: nil } if hour.closed?

    { day_of_week: hour.day_of_week, is_closed: false, opens_at: hour.opens_at, closes_at: hour.closes_at }
  end
end
