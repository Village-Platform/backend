module Api
  module V1
    class ListingsController < BaseController
      include ImageUploadParam

      before_action :authenticate_user!

      def create
        authorize Listing
        listing = Listings::Create.call(owner: current_user, attributes: permitted_attributes(Listing),
                                        images: image_upload_list(:images) || [])
        render_record(listing, ListingSerializer, status: :created)
      end
    end
  end
end
