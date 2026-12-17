class FirmAdvertisementSerializer
  def self.render(advertisement)
    firm = advertisement.firm
    {
      id: advertisement.id,
      position: advertisement.position,
      firm: {
        id: firm.id,
        name: firm.name,
        verified: firm.verified,
        description: firm.description,
        phone: firm.phone,
        whatsapp: firm.whatsapp,
        address: firm.address,
        latitude: firm.latitude&.to_f,
        longitude: firm.longitude&.to_f,
        working_hours: firm.working_hours,
        category: {
          id: firm.category.id,
          name: firm.category.name,
          icon: firm.category.icon,
          icon_url: firm.category.icon_url
        },
        attachments: firm.attachments.map { AttachmentSerializer.render(_1) }
      }
    }
  end
end
