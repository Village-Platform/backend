# == Schema Information
#
# Table name: listing_favorites
#
#  id         :bigint           not null, primary key
#  created_at :datetime         not null
#  listing_id :bigint           not null
#  user_id    :bigint           not null
#
# Indexes
#
#  index_listing_favorites_on_listing_id              (listing_id)
#  index_listing_favorites_on_user_id_and_listing_id  (user_id,listing_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (listing_id => listings.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
# A listing a user saved. One per user and listing, enforced by a unique index.
class ListingFavorite < ApplicationRecord
  belongs_to :user, inverse_of: :listing_favorites
  belongs_to :listing, inverse_of: :favorites
end
