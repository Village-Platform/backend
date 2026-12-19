module Admin
  # Every report on a market listing, newest first, to act on the listing they point at. Admins
  # read; super admins dismiss a report (delete it), which also stops it counting toward sending
  # the listing back to review (Listings::Report).
  class ListingReportsController < BaseController
    def index
      scope = ListingReport.includes(:reporter, listing: :category).order(created_at: :desc, id: :desc)
      scope = scope.where(reason: params[:reason]) if ListingReport.reasons.key?(params[:reason])
      if Listing.statuses.key?(params[:status])
        scope = scope.where(listing_id: Listing.with_deleted.where(status: params[:status]).select(:id))
      end
      if params[:q].present?
        scope = scope.where(listing_id: Listing.with_deleted.search(params[:q]).select(:id))
      end

      @reports, @meta = paginate(scope)
      @listing_report_counts = ListingReport.where(listing_id: @reports.map(&:listing_id).uniq).group(:listing_id).count
    end

    def destroy
      ListingReport.find(params[:id]).destroy!
      redirect_back_or_to admin_listing_reports_path, notice: "تم تجاهل البلاغ."
    end

    def bulk_destroy
      bulk_apply(ListingReport.all, label: "تجاهل", fallback: admin_listing_reports_path) { _1.destroy.present? }
    end
  end
end
