module Api
  module V1
    class ListingCategoriesController < BaseController
      # Top-level categories; one with sub-types (عقارات وأراضي) lists them in `sub_types`.
      def index
        scope = ListingCategory.active.roots.ordered.includes(:children)
        scope = scope.where.not(id: ListingCategory.real_estate.select(:id)) unless real_estate_enabled?
        records, meta = paginate(scope, per_page: Pagination::MAX_PER_PAGE)
        render_collection(records, meta, ListingCategorySerializer)
      end

      # GET /listing_categories/:id/attributes: what the listing form asks for in this category.
      def attributes
        category = ListingCategory.active.includes(:children, parent: :attribute_definitions).find(params[:id])
        render json: { data: ListingCategorySerializer.form(category) }
      end
    end
  end
end
