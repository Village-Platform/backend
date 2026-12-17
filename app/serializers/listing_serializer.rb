# A listing as its owner sees it (create, edit, "my listings").
#
# Expects :category and `images: { file_attachment: :blob }` to be preloaded on collections.
# Photo URLs are relative paths to Active Storage's proxy, like AttachmentSerializer's, but to the
# resized variants (ListingImage): `url` up to 1280px, `thumb_url` up to 400px. The upload itself
# is never served.
class ListingSerializer
  # `can` tells the apps which controls to show for `user`; the policy still decides.
  def self.render(listing, user: nil)
    images = listing.images.map { |image| render_image(image) }
    {
      id: listing.id,
      title: listing.title.to_s, # "" without one (never null: shipped apps need a string)
      description: listing.description,
      price: listing.price,
      price_type: listing.price_type,
      condition: listing.condition,
      location_note: listing.location_note,
      status: listing.status,
      rejection_reason: listing.rejection_reason,
      category: { id: listing.category.id, name: listing.category.name, icon: listing.category.icon },
      cover_thumb_url: images.first&.dig(:thumb_url),
      images:,
      approved_at: listing.approved_at,
      expires_at: listing.expires_at,
      days_left: listing.days_left,
      sold_at: listing.sold_at,
      created_at: listing.created_at,
      updated_at: listing.updated_at,
      can: ListingSerializer.can(listing, user)
    }
  end

  def self.can(listing, user)
    policy = ListingPolicy.new(user, listing)
    { update: policy.update?, destroy: policy.destroy?, favorite: policy.favorite?, report: policy.report?,
      review: policy.review? }
  end

  def self.render_image(image)
    { id: image.id, position: image.position, url: variant_path(image, :large), thumb_url: variant_path(image, :thumb) }
  end

  def self.variant_path(image, name)
    Rails.application.routes.url_helpers.rails_storage_proxy_path(image.file.variant(name), only_path: true)
  end
end
