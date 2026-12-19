module Admin
  class DashboardController < BaseController
    def show
      @stats = {
        pending_firms: Firm.pending.count,
        firms: Firm.count,
        pending_articles: Article.pending.count,
        users: User.count,
        published_articles: Article.published.count,
        deleted_firms: Firm.only_deleted.count,
        deleted_users: User.only_deleted.count,
        deleted_articles: Article.only_deleted.count,
        total_deleted: Firm.only_deleted.count + User.only_deleted.count + Article.only_deleted.count,
        pending_listings: Listing.pending.count,
        pending_wanted: WantedRequest.pending.count
      }
      @real_estate = real_estate_stats
      # Ordered so the view can take the maximum off the front instead of scanning.
      @firms_by_category = Firm.visible.joins(:category).group("categories.name").count.sort_by { |_, n| -n }
      @pending_firms = Firm.pending.includes(:category, :owner).order(:created_at).limit(10)
      @activity = Dashboards::RecentActivity.call(limit: 6)
    end

    private

    # عقارات وأراضي at a glance: what is live, waiting, rented, and what residents are asking for.
    def real_estate_stats
      listings = Listing.where(category_id: ListingCategory.real_estate.select(:id))
      {
        live: listings.visible.count,
        pending: listings.pending.count,
        rented: listings.rented.count,
        for_sale: listings.visible.for_sale.count,
        for_rent: listings.visible.for_rent.count,
        wanted: WantedRequest.visible.count,
        market: Listing.visible.without_real_estate.count,
        by_type: listings.visible.joins(:category).group("listing_categories.name").count.sort_by { |_, n| -n }
      }
    end
  end
end
