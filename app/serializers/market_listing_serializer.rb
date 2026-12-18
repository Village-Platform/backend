# A listing in the market's lists (browse, favorites). Never carries the seller's phone: that is
# only in MarketListingDetailsSerializer.
#
# Expects :category and `images: { file_attachment: :blob }` to be preloaded. `favorite_ids` is
# the set of listing ids the current user saved (empty for guests), read once per page.
class MarketListingSerializer
  def self.render(listing, favorite_ids: Set.new)
    cover = listing.images.first
    {
      id: listing.id,
      title: listing.title.to_s, # "" without one (never null: shipped apps need a string)
      price: listing.price,
      price_type: listing.price_type,
      condition: listing.condition,
      cover_thumb_url: cover && ListingSerializer.variant_path(cover, :thumb),
      category: ListingSerializer.category(listing.category),
      location_note: listing.location_note,
      created_at: listing.created_at,
      is_favorite: favorite_ids.include?(listing.id)
    }.merge(ListingSerializer.real_estate(listing))
  end
end
