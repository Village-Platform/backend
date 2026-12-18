# One listing as the market shows it (GET /api/v1/listings/:id), to anyone who may open it.
#
# `contact` is the seller's account phone and a WhatsApp link to it, for signed-in users only: it
# is a resident's own number, and a guest token is free to get. Guests receive null.
class MarketListingDetailsSerializer
  def self.render(listing, user: nil)
    owner = listing.owner
    MarketListingSerializer.render(listing, favorite_ids: favorite_ids(listing, user)).merge(
      description: listing.description,
      status: listing.status,
      expires_at: listing.expires_at,
      images: listing.images.map { |image| ListingSerializer.render_image(image) },
      attributes: listing.specs,
      # The filled-in attributes with Arabic labels and values, in the form's order.
      attribute_rows: listing.attribute_rows,
      # Kept for old app versions; new ones read `can` (ListingPolicy) for the controls.
      mine: user.present? && listing.owner_id == user.id,
      can: ListingSerializer.can(listing, user),
      seller: {
        id: owner.id,
        first_name: owner.first_name,
        verified: owner.verified,
        member_since: owner.created_at.to_date,
        active_listings_count: owner.listings.visible.count
      },
      contact: user && contact(owner.phone)
    )
  end

  def self.favorite_ids(listing, user) = Favorite.ids_for(user, [ listing ])

  # wa.me wants the international number without "+" or leading zeros: 01012345678 -> 201012345678.
  def self.contact(phone)
    digits = phone.to_s.delete("+")
    international = if digits.start_with?("0020") then digits.delete_prefix("00")
    elsif digits.start_with?("20") && digits.length == 12 then digits
    elsif digits.start_with?("0") then "20#{digits.delete_prefix('0')}"
    else digits
    end
    { phone:, whatsapp_link: "https://wa.me/#{international}" }
  end
end
