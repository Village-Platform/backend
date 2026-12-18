# After a real estate listing is approved (Listings::Review), finds the enabled saved searches it
# matches, in its sub-type or the whole section, and tells their owners (SavedSearches::Notify).
# The listing's own owner is never alerted about it.
class SavedSearchMatchJob < ApplicationJob
  queue_as :default

  def perform(listing_id)
    listing = Listing.visible.includes(category: :parent).find_by(id: listing_id)
    return unless listing&.real_estate?

    SavedSearch.enabled.where(category_id: [ listing.category_id, listing.category.parent_id ].compact)
               .where.not(user_id: listing.owner_id).where(user_id: User.where(deleted_at: nil).select(:id))
               .includes(:user).find_each do |search|
      SavedSearches::Notify.call(search, listing) if search.matches?(listing)
    rescue StandardError => e
      Rails.logger.error("[SavedSearchMatchJob] search_id=#{search.id} listing_id=#{listing_id} #{e.class}: #{e.message}")
    end
  end
end
