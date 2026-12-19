module Admin
  # The market's listings. Admins review them (approve, reject, delete, inspected); super admins also
  # edit them, change their status without the owner's limits (Listings::Moderate) and bring back
  # deleted ones.
  class ListingsController < BaseController
    before_action :set_listing, only: %i[show edit update destroy approve reject inspection republish expire mark_closed restore]
    before_action :refuse_deleted, only: %i[edit update destroy approve reject inspection republish expire mark_closed]
    allow_reviewers :index, :show, :destroy, :approve, :reject, :inspection, :bulk_approve, :bulk_destroy

    def index
      scope = params[:deleted].present? ? Listing.only_deleted : Listing.all
      scope = scope.includes({ category: :parent }, :owner, images: { file_attachment: :blob })
                   .order(created_at: :desc, id: :desc)
      scope = scope.where(status: params[:status]) if Listing.statuses.key?(params[:status])
      scope = in_category(scope)
      scope = in_section(scope)
      scope = scope.where.not(flagged_at: nil) if params[:flagged].present?
      scope = scope.search(params[:q]) if params[:q].present?

      @listings, @meta = paginate(scope)
      @report_counts = ListingReport.where(listing_id: @listings.map(&:id)).group(:listing_id).count
    end

    def show
      @reports_pagy, @reports = tab_pagy(@listing.reports.includes(:reporter).order(created_at: :desc), :reports)
      @favorites_pagy, @favorites = tab_pagy(@listing.favorites.includes(:user).order(created_at: :desc), :favorites)
    end

    # The fields a reviewer may set right: the text, the price, the category within its section, the
    # place. No review and no notification; an owner's edit is reviewed (Listings::Update).
    def edit
      @categories = category_choices
    end

    def update
      @categories = category_choices
      @listing.assign_attributes(listing_params)
      @listing.errors.add(:category, :inclusion) if @listing.category_id_changed? && @categories.exclude?(@listing.category)
      if @listing.errors.none? && @listing.save
        redirect_to admin_listing_path(@listing), notice: "تم حفظ التعديلات على الإعلان."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def republish = moderate(:republish, "تم نشر الإعلان في السوق لمدة #{ArabicText.digits(@listing.duration.in_days.to_i)} يوماً.")
    def expire = moderate(:expire, "تم إنهاء الإعلان.")
    def mark_closed = moderate(:close, @listing.for_rent? ? "تم تعليم الإعلان «اتأجر»." : "تم تعليم الإعلان «اتباع».")
    def restore = moderate(:restore, "تمت استعادة الإعلان.")

    def destroy
      Listings::Review.remove(listing: @listing, reviewer: current_admin)
      redirect_to admin_listings_path, notice: "تم حذف الإعلان من السوق."
    end

    def approve
      Listings::Review.approve(listing: @listing, reviewer: current_admin)
      redirect_back_or_to admin_listing_path(@listing), notice: "تم نشر الإعلان وإشعار صاحبه."
    rescue Submissions::ReviewError
      redirect_back_or_to admin_listing_path(@listing), alert: "الإعلان ليس بانتظار المراجعة."
    end

    def reject
      reason = [ params[:preset], params[:reason] ].map { _1.to_s.strip }.compact_blank.join(" — ")
      return redirect_to admin_listing_path(@listing), alert: "يجب اختيار أو كتابة سبب الرفض." if reason.blank?

      Listings::Review.reject(listing: @listing, reviewer: current_admin, reason:)
      redirect_to admin_listing_path(@listing), notice: "تم رفض الإعلان وإشعار صاحبه."
    rescue Submissions::ReviewError
      redirect_to admin_listing_path(@listing), alert: "لا يمكن رفض الإعلان في حالته الحالية."
    end

    # تمت المعاينة: an admin saw the property; the apps show a badge.
    def inspection
      @listing.update!(is_inspected: !@listing.is_inspected)
      redirect_back_or_to admin_listing_path(@listing),
                          notice: @listing.is_inspected ? "تم تعليم الإعلان «تمت المعاينة»." : "تم إلغاء «تمت المعاينة»."
    end

    # The same review service as the row's "نشر" button; a listing not waiting is skipped.
    def bulk_approve
      bulk_apply(Listing.all, label: "نشر", fallback: admin_listings_path) do |listing|
        Listings::Review.approve(listing:, reviewer: current_admin)
        true
      rescue Submissions::ReviewError
        false
      end
    end

    def bulk_restore
      bulk_restore_in(Listing.all, fallback: admin_listings_path(deleted: 1))
    end

    def bulk_destroy
      bulk_apply(Listing.all, label: "حذف", fallback: admin_listings_path) do |listing|
        Listings::Review.remove(listing:, reviewer: current_admin)
        true
      end
    end

    private

    def refuse_deleted
      redirect_to admin_listing_path(@listing), alert: "الإعلان محذوف. استعده أولاً." if @listing.deleted?
    end

    def moderate(action, notice)
      Listings::Moderate.public_send(action, @listing)
      redirect_back_or_to admin_listing_path(@listing), notice:
    rescue Listings::StateError
      redirect_back_or_to admin_listing_path(@listing), alert: "لا يمكن تنفيذ هذا الإجراء على الإعلان في حالته الحالية."
    end

    def listing_params
      permitted = %i[ title description price_type price location_note category_id ]
      permitted += @listing.real_estate? ? %i[ location_area ] : %i[ condition ]
      params.require(:listing).permit(*permitted)
    end

    # Where it may move: another real estate type, or another category of the rest of the market,
    # never across the two (their fields differ).
    def category_choices
      if @listing.real_estate?
        ListingCategory.real_estate.where.not(parent_id: nil).ordered
      else
        ListingCategory.roots.where.missing(:children).where.not(id: ListingCategory.real_estate.select(:id)).ordered
      end
    end

    # One category from أقسام السوق: itself and its types.
    def in_category(scope)
      category = ListingCategory.find_by(id: params[:listing_category_id]) if params[:listing_category_id].present?
      @filter_category = category
      category ? scope.where(category_id: category.self_and_children_ids) : scope
    end

    # عقارات وأراضي or the rest of the market, then one sub-type and the deal (real estate only).
    def in_section(scope)
      @real_estate_types = ListingCategory.real_estate.where.not(parent_id: nil).ordered
      case params[:section]
      when "real_estate"
        scope = scope.where(category_id: ListingCategory.real_estate.select(:id))
        scope = scope.where(category_id: params[:category_id]) if @real_estate_types.map { _1.id.to_s }.include?(params[:category_id])
        scope = scope.where(deal_type: params[:deal_type]) if Listing.deal_types.key?(params[:deal_type])
        scope
      when "market" then scope.without_real_estate
      else scope
      end
    end

    # A deleted listing is still shown, and can be restored.
    def set_listing
      @listing = Listing.with_deleted.find(params[:id])
    end
  end
end
