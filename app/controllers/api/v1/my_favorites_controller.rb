module Api
  module V1
    # The user's favorites of one kind, latest saved first, still public ones only:
    #   GET /api/v1/me/favorites           listings (the first kind; payload kept for shipped apps)
    #   GET /api/v1/me/favorites/firms
    #   GET /api/v1/me/favorites/articles
    class MyFavoritesController < BaseController
      before_action :authenticate_user!

      def index
        records, meta = page_of(Listing.visible.includes(:category, images: { file_attachment: :blob }),
                                per_page: ListingsController::PER_PAGE)
        favorite_ids = records.map(&:id).to_set
        render json: { data: records.map { MarketListingSerializer.render(_1, favorite_ids:) }, meta: }
      end

      def firms
        records, meta = page_of(Firm.visible.includes(:hours, category: { icon_image_attachment: :blob },
                                                              attachments_attachments: :blob, owner: { avatar_attachment: :blob }))
        render_collection(records, meta, FirmSerializer, user: current_user, favorite_ids: records.map(&:id).to_set)
      end

      def articles
        records, meta = page_of(Article.published.includes({ author: { avatar_attachment: :blob } }, attachments_attachments: :blob))
        render_collection(records, meta, ArticleSerializer, user: current_user,
                                                            engagement: Articles::Engagement.load(records, current_user))
      end

      private

      def page_of(scope, **)
        scope = scope.joins(:favorites).where(favorites: { user_id: current_user.id })
                     .reorder("favorites.created_at DESC", id: :desc)
        paginate(scope, **)
      end
    end
  end
end
