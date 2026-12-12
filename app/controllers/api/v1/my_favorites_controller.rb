module Api
  module V1
    class MyFavoritesController < BaseController
      before_action :authenticate_user!

      def index
        scope = Listing.visible.joins(:favorites).where(listing_favorites: { user_id: current_user.id })
                       .includes(:category, images: { file_attachment: :blob })
                       .order("listing_favorites.created_at DESC", id: :desc)

        records, meta = paginate(scope, per_page: ListingsController::PER_PAGE)
        favorite_ids = records.map(&:id).to_set
        render json: { data: records.map { MarketListingSerializer.render(_1, favorite_ids:) }, meta: }
      end
    end
  end
end
