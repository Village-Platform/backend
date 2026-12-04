module Api
  module V1
    class ListingReportsController < BaseController
      before_action :authenticate_user!

      def create
        listing = Listing.visible.find(params[:listing_id])
        authorize listing, :report?
        Listings::Report.call(listing:, reporter: current_user, reason: params.require(:reason), note: params[:note])
        head :created
      rescue ActiveRecord::RecordNotUnique
        render_error(:conflict, "already_reported")
      end
    end
  end
end
