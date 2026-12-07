module Api
  module V1
    class ListingCategoriesController < BaseController
      def index
        records, meta = paginate(ListingCategory.active.ordered, per_page: Pagination::MAX_PER_PAGE)
        render_collection(records, meta, ListingCategorySerializer)
      end
    end
  end
end
