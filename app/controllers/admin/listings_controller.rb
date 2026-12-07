module Admin
  class ListingsController < BaseController
    before_action :set_listing, only: %i[show destroy approve reject]
    allow_reviewers :index, :show, :destroy, :approve, :reject

    def index
      scope = Listing.includes(:category, :owner, images: { file_attachment: :blob }).order(created_at: :desc, id: :desc)
      scope = scope.where(status: params[:status]) if Listing.statuses.key?(params[:status])
      scope = scope.where.not(flagged_at: nil) if params[:flagged].present?
      scope = scope.search(params[:q]) if params[:q].present?

      @listings, @meta = paginate(scope)
      @report_counts = ListingReport.where(listing_id: @listings.map(&:id)).group(:listing_id).count
    end

    def show
      @reports = @listing.reports.includes(:reporter).order(:created_at)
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

    private

    def set_listing
      @listing = Listing.find(params[:id])
    end
  end
end
