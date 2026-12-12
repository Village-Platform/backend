module Api
  module V1
    class HomeBannersController < BaseController
      def index
        records, meta = paginate(HomeBanner.active.with_attached_image.ordered)
        render_collection(records, meta, HomeBannerSerializer)
      end
    end
  end
end
