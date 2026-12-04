module Api
  module V1
    class ListingFavoritesController < BaseController
      before_action :authenticate_user!

      def create
        listing = policy_scope(Listing).find(params[:listing_id])
        authorize listing, :favorite?
        ListingFavorite.create_or_find_by!(user: current_user, listing:)
        render json: { data: { listing_id: listing.id, is_favorite: true } }
      end

      # Idempotent, and works after the listing has left the market.
      def destroy
        current_user.listing_favorites.where(listing_id: params[:listing_id]).delete_all
        render json: { data: { listing_id: params[:listing_id].to_i, is_favorite: false } }
      end
    end
  end
end
