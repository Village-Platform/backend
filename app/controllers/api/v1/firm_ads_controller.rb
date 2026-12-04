module Api
  module V1
    class FirmAdsController < BaseController
      def index
        scope = FirmAdvertisement.for_visible_firms.includes(
          firm: [ { category: { icon_image_attachment: :blob } }, { attachments_attachments: :blob } ]
        ).ordered
        records, meta = paginate(scope)
        render_collection(records, meta, FirmAdvertisementSerializer)
      end
    end
  end
end
