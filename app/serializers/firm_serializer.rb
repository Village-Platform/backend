class FirmSerializer
  # Expects :category (and its icon attachment), :hours and the attachments' blobs to be preloaded on collections.
  # `latitude` / `longitude` are the map location (null without one). `is_open_now` is null when the
  # firm has no structured hours; `working_hours` stays the old free text.
  # `can` tells the apps which controls to show for `user` (nil = guest); the policy still decides.
  # `ordering` is food ordering through DorfSys (Dorfsys::Availability): `available` shows the order
  # button, `open_now` is DorfSys's, and null when the firm doesn't order through DorfSys. The states
  # and what the app shows for each: docs/food-ordering-api.md.
  def self.render(firm, user: nil, at: Time.current)
    policy = FirmPolicy.new(user, firm)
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
      status: firm.status,
      rejection_reason: firm.rejection_reason,
      owner_id: firm.owner_id,
      # Public card for the owner (PublicUserSerializer), null for staff-owned entries (Firm#public_owner).
      owner: PublicUserSerializer.summary(firm.public_owner),
      category: { id: firm.category.id, name: firm.category.name, icon: firm.category.icon, icon_url: firm.category.icon_url },
      attachments: firm.attachments.map { AttachmentSerializer.render(_1) },
      created_at: firm.created_at,
      ordering: Dorfsys::Availability.for(firm).to_h,
      can: { update: policy.update?, destroy: policy.destroy?, moderate: policy.moderate?, review: policy.review? }
    }
  end

  def self.render_hour(hour)
    return { day_of_week: hour.day_of_week, is_closed: true, opens_at: nil, closes_at: nil } if hour.closed?

    { day_of_week: hour.day_of_week, is_closed: false, opens_at: hour.opens_at, closes_at: hour.closes_at }
  end
end
