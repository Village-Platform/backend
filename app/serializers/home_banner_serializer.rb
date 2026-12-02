class HomeBannerSerializer
  def self.render(banner)
    {
      id: banner.id,
      title: banner.title,
      description: banner.description,
      image_url: (AttachmentSerializer.path(banner.image) if banner.image.attached?),
      destination: banner.destination,
      position: banner.position
    }
  end
end
