module Api
  module V1
    class ListingReportsController < BaseController
      before_action :authenticate_user!
      rate_limit to: 30, within: 1.minute, by: -> { current_user.id },
                 with: -> { render_error(:too_many_requests, "rate_limited") }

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
