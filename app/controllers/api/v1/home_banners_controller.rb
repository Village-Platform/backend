module Api
  module V1
    class HomeBannersController < BaseController
      def index
        records, meta = paginate(HomeBanner.active.with_attached_image.with_attached_video.ordered)
        render_collection(records, meta, HomeBannerSerializer)
      end
    end
  end
end
