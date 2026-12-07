module Api
  module V1
    class MySummaryController < BaseController
      before_action :authenticate_user!

      # GET /api/v1/me/summary: how many of the user's own firms, articles and listings are in each state.
      def show
        render json: { data: {
          businesses: firm_counts,
          news: article_counts,
          listings: listing_counts
        } }
      end

      private

      # A rejected firm is suspended with a reason; one suspended without a reason was taken down
      # by a moderator.
      def firm_counts
        counts = current_user.firms.group(:status, Arel.sql("NULLIF(rejection_reason, '') IS NOT NULL")).count
        count = ->(status, rejected) { counts.fetch([ status, rejected ], 0) }
        tally(
          pending: count.("pending", false) + count.("pending", true),
          published: count.("active", false) + count.("active", true),
          rejected: count.("suspended", true),
          suspended: count.("suspended", false)
        )
      end

      def article_counts
        counts = current_user.articles.group(:review_status).count
        tally(pending: counts.fetch("pending", 0), published: counts.fetch("approved", 0), rejected: counts.fetch("rejected", 0))
      end

      def listing_counts
        counts = current_user.listings.group(:status).count
        tally(**Listing.statuses.keys.to_h { [ _1.to_sym, counts.fetch(_1, 0) ] }.tap { _1[:published] = _1.delete(:active) })
      end

      def tally(**counts) = counts.merge(total: counts.values.sum)
    end
  end
end
