module Admin
  # نبهني: the users' alerts on the real estate market, to see what people look for. Read only;
  # they are the users' own.
  class SavedSearchesController < BaseController
    def index
      scope = SavedSearch.includes(:user, category: :parent).order(created_at: :desc, id: :desc)
      scope = scope.where(is_enabled: params[:enabled] == "true") if params[:enabled].in?(%w[true false])
      if (category = ListingCategory.find_by(id: params[:listing_category_id]))
        scope = scope.where(category_id: category.self_and_children_ids)
      end
      scope = scope.where("saved_searches.label ILIKE ?", like(params[:q])) if params[:q].present?

      @searches, @meta = paginate(scope)
      @categories = ListingCategory.real_estate.ordered
    end
  end
end
