module Api
  module V1
    class MyListingsController < BaseController
      include ImageUploadParam
      include ListingAttributesParam

      before_action :authenticate_user!
      before_action :set_listing, except: :index

      def index
        scope = current_user.listings.includes(*Listing::SERIALIZER_INCLUDES).latest_first
        scope = scope.where(status: statuses) if params[:status].present?

        records, meta = paginate(scope)
        render_collection(records, meta, ListingSerializer, user: current_user)
      end

      def update
        authorize @listing
        Listings::Update.call(listing: @listing, attributes: listing_attributes, specs: listing_attributes_param,
                              images: image_upload_list(:images, ids: true, strip_metadata: true))
        render_record(@listing.reload, ListingSerializer, user: current_user)
      end

      def sold
        authorize @listing, :update?
        Listings::MarkSold.call(listing: @listing)
        render_record(@listing, ListingSerializer, user: current_user)
      end

      def renew
        authorize @listing, :update?
        Listings::Renew.call(listing: @listing)
        render_record(@listing, ListingSerializer, user: current_user)
      end

      # POST /me/listings/:id/rented: a rent listing closed as rented (اتأجر).
      def rented
        authorize @listing, :update?
        Listings::MarkRented.call(listing: @listing)
        render_record(@listing, ListingSerializer, user: current_user)
      end

      # POST /me/listings/:id/available: back on the market (متاحة تاني), without review.
      def available
        authorize @listing, :update?
        Listings::MarkAvailable.call(listing: @listing)
        render_record(@listing, ListingSerializer, user: current_user)
      end

      def destroy
        authorize @listing
        @listing.destroy!
        head :no_content
      end

      private

      def set_listing
        @listing = current_user.listings.find(params[:id])
      end

      def listing_attributes
        params.key?(:listing) ? permitted_attributes(@listing) : {}
      end

      def statuses
        list = params[:status].to_s.split(",").map(&:strip)
        raise ActionController::ParameterMissing, :status unless list.all? { Listing.statuses.key?(_1) }

        list
      end
    end
  end
end
