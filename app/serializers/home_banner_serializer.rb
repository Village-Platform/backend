class HomeBannerSerializer
  def self.render(banner)
    {
      id: banner.id,
      title: banner.title,
      description: banner.description,
      image_url: (AttachmentSerializer.path(banner.image) if banner.image.attached?),
      # Added later: older apps ignore it and keep showing image_url, which is the video's poster.
      video_url: (AttachmentSerializer.path(banner.video) if banner.video.attached?),
      destination: banner.destination,
      position: banner.position
    }
  end
end
