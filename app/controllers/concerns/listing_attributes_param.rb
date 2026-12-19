# listing[attributes][…]: a listing's sub-type fields (rooms, furnishing, …), as a plain hash, or
# nil when the request sends none. Never mass-assigned: RealEstate::Specs keeps only the keys the
# category defines (an unknown one is a per-field error) and casts every value.
module ListingAttributesParam
  extend ActiveSupport::Concern

  private

  def listing_attributes_param
    value = params.dig(:listing, :attributes)
    return if value.nil?

    value.respond_to?(:to_unsafe_h) ? value.to_unsafe_h : {}
  end
end
