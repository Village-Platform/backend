module Api
  module V1
    class ListingsController < BaseController
      include ImageUploadParam
      include ListingAttributesParam

      PER_PAGE = 20
      # Prices sort by the whole price (a real estate listing priced per m² or قيراط by its total).
      SORTS = {
        "newest" => [ { created_at: :desc, id: :desc } ],
        "price_asc" => [ Arel.sql("#{Listing::WHOLE_PRICE_SQL} ASC"), { id: :desc } ],
        "price_desc" => [ Arel.sql("#{Listing::WHOLE_PRICE_SQL} DESC"), { id: :desc } ]
      }.freeze

      before_action :authenticate_user!, except: %i[index show]

      # Filters: Listings::Filter (the same ones saved searches use).
      def index
        scope = policy_scope(Listing).visible.includes(*Listing::SERIALIZER_INCLUDES)
        scope = scope.without_real_estate unless real_estate_enabled?
        scope = Listings::Filter.apply(scope, Listings::Filter.normalize(params))
        scope = scope.order(*SORTS.fetch(params[:sort].presence || "newest") { raise ActionController::ParameterMissing, :sort })

        records, meta = paginate(scope, per_page: PER_PAGE)
        favorite_ids = Favorite.ids_for(current_user, records)
        render json: { data: records.map { MarketListingSerializer.render(_1, favorite_ids:) }, meta: }
      end

      def show
        listing = policy_scope(Listing).includes(*Listing::SERIALIZER_INCLUDES, :owner).find(params[:id])
        authorize listing
        render_record(listing, MarketListingDetailsSerializer, user: current_user)
      end

      def create
        authorize Listing
        listing = Listings::Create.call(owner: current_user, attributes: permitted_attributes(Listing),
                                        specs: listing_attributes_param, images: image_upload_list(:images, strip_metadata: true) || [])
        render_record(listing, ListingSerializer, status: :created, user: current_user)
      end
    end
  end
end
