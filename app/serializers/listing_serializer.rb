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
      category: ListingSerializer.category(listing.category),
      cover_thumb_url: images.first&.dig(:thumb_url),
      images:,
      approved_at: listing.approved_at,
      expires_at: listing.expires_at,
      days_left: listing.days_left,
      sold_at: listing.sold_at,
      rented_at: listing.rented_at,
      created_at: listing.created_at,
      updated_at: listing.updated_at,
      can: ListingSerializer.can(listing, user)
    }.merge(ListingSerializer.real_estate(listing), attributes: listing.specs)
  end

  def self.category(category)
    { id: category.id, name: category.name, icon: category.icon, key: category.key, parent_id: category.parent_id }
  end

  # The real estate fields and what is worked out from them, for every listing (null / empty
  # outside real estate, where total_price is the price and price_text the usual one).
  # Expects `category: [ :attribute_definitions, { parent: :attribute_definitions } ]` preloaded on
  # collections, for the option labels in `facts`.
  def self.real_estate(listing)
    {
      sub_type: listing.sub_type,
      deal_type: listing.deal_type,
      rent_period: listing.rent_period,
      advertiser_type: listing.advertiser_type,
      price_unit: listing.price_unit,
      location_area: listing.location_area,
      is_inspected: listing.is_inspected,
      total_price: listing.real_estate? ? listing.total_price : listing.price,
      price_text: listing.price_text,
      area_display: listing.area_display,
      facts: listing.facts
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
