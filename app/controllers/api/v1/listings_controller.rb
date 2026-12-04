module Api
  module V1
    class ListingsController < BaseController
      include ImageUploadParam

      PER_PAGE = 20
      SORTS = {
        "newest" => [ { created_at: :desc, id: :desc } ],
        "price_asc" => [ Arel.sql("COALESCE(listings.price, 0) ASC"), { id: :desc } ],
        "price_desc" => [ Arel.sql("COALESCE(listings.price, 0) DESC"), { id: :desc } ]
      }.freeze

      before_action :authenticate_user!, except: %i[index show]

      def index
        scope = policy_scope(Listing).visible.includes(:category, images: { file_attachment: :blob })
        scope = scope.where(category_id: params[:category_id]) if params[:category_id].present?
        scope = scope.where(condition: enum_param(:condition, Listing.conditions)) if params[:condition].present?
        scope = scope.where(price_type: enum_param(:price_type, Listing.price_types)) if params[:price_type].present?
        scope = filter_price(scope)
        scope = scope.search(params[:q]) if params[:q].present?
        scope = scope.order(*SORTS.fetch(params[:sort].presence || "newest") { raise ActionController::ParameterMissing, :sort })

        records, meta = paginate(scope, per_page: PER_PAGE)
        favorite_ids = current_user ? current_user.listing_favorites.where(listing_id: records.map(&:id)).pluck(:listing_id).to_set : Set.new
        render json: { data: records.map { MarketListingSerializer.render(_1, favorite_ids:) }, meta: }
      end

      def show
        listing = policy_scope(Listing).includes(:category, :owner, images: { file_attachment: :blob }).find(params[:id])
        authorize listing
        render_record(listing, MarketListingDetailsSerializer, user: current_user)
      end

      def create
        authorize Listing
        listing = Listings::Create.call(owner: current_user, attributes: permitted_attributes(Listing),
                                        images: image_upload_list(:images, strip_metadata: true) || [])
        render_record(listing, ListingSerializer, status: :created)
      end

      private

      def enum_param(key, mapping)
        value = params[key].to_s
        raise ActionController::ParameterMissing, key unless mapping.key?(value)

        value
      end

      # A free item counts as price 0, so it shows under any maximum.
      def filter_price(scope)
        min = integer_param(:min_price)
        max = integer_param(:max_price)
        return scope unless min || max

        scope.where("COALESCE(listings.price, 0) BETWEEN ? AND ?", min || 0, max || Listing::MAX_PRICE)
      end

      def integer_param(key)
        return if params[key].blank?

        Integer(params[key].to_s, 10).clamp(0, Listing::MAX_PRICE)
      rescue ArgumentError
        raise ActionController::ParameterMissing, key
      end
    end
  end
end
