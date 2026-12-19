module Admin
  class ListingsController < BaseController
    before_action :set_listing, only: %i[show destroy approve reject inspection]
    allow_reviewers :index, :show, :destroy, :approve, :reject, :inspection, :bulk_approve, :bulk_destroy

    def index
      scope = Listing.includes({ category: :parent }, :owner, images: { file_attachment: :blob })
                     .order(created_at: :desc, id: :desc)
      scope = scope.where(status: params[:status]) if Listing.statuses.key?(params[:status])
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

    def bulk_destroy
      bulk_apply(Listing.all, label: "حذف", fallback: admin_listings_path) do |listing|
        Listings::Review.remove(listing:, reviewer: current_admin)
        true
      end
    end

    private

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

    def set_listing
      @listing = Listing.find(params[:id])
    end
  end
end
