module Admin
  # The market's sections (أقسام السوق): its categories, and the real estate section with its
  # sub-types. Admins read; super admins change.
  #
  # New categories are top-level: the apps show sub-types for the real estate section only. That
  # section and its sub-types (ListingCategory#known?) are the code's: they can be renamed,
  # reordered and hidden here, never deleted or moved, and no sub-type is added to them, since
  # each one has its own fields and price units in RealEstate::Catalog.
  class ListingCategoriesController < BaseController
    before_action :set_category, only: %i[show edit update destroy toggle]

    def index
      scope = ListingCategory.roots.includes(:children).ordered
      scope = scope.where(active: params[:active] == "true") if params[:active].in?(%w[true false])
      scope = scope.where("listing_categories.name ILIKE ?", like(params[:q])) if params[:q].present?
      @categories = scope.to_a
      @listing_counts = Listing.group(:category_id).count
      @wanted_counts = WantedRequest.group(:category_id).count
    end

    def show
      ids = @category.self_and_children_ids
      @listings_pagy, @listings = tab_pagy(Listing.where(category_id: ids).includes(:category).order(created_at: :desc, id: :desc), :listings)
      @definitions = @category.attribute_definitions_with_parent
    end

    def new
      @category = ListingCategory.new(position: (ListingCategory.roots.maximum(:position) || 0) + 1, icon: "other")
    end

    def create
      @category = ListingCategory.new(category_params)
      if @category.save
        redirect_to admin_listing_categories_path, notice: "تمت إضافة القسم."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      if @category.update(category_params)
        redirect_to admin_listing_category_path(@category), notice: "تم حفظ التعديلات."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def toggle
      @category.update!(active: !@category.active)
      redirect_back_or_to admin_listing_categories_path,
                          notice: @category.active? ? "القسم ظاهر في التطبيق." : "تم إخفاء القسم من التطبيق."
    end

    def destroy
      destroy_and_redirect(@category, admin_listing_categories_path)
    end

    def bulk_activate
      bulk_apply(ListingCategory.all, label: "إظهار", fallback: admin_listing_categories_path) { _1.update(active: true) }
    end

    def bulk_deactivate
      bulk_apply(ListingCategory.all, label: "إخفاء", fallback: admin_listing_categories_path) { _1.update(active: false) }
    end

    def bulk_destroy
      bulk_destroy_in(ListingCategory.all, fallback: admin_listing_categories_path)
    end

    private

    def set_category
      @category = ListingCategory.find(params[:id])
    end

    # The code's categories keep their icon (the apps pick it by key).
    def category_params
      permitted = %i[ name position active ]
      permitted << :icon unless @category&.known?
      params.require(:listing_category).permit(*permitted)
    end
  end
end
