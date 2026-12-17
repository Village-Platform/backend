module Admin
  # The DorfSys restaurants opted in to Aghour, the ones no firm is linked to first, and the firms
  # linked to a restaurant DorfSys no longer lists. Reviewers can read it; linking is on the firm
  # page, for super admins.
  class DorfsysRestaurantsController < BaseController
    def index
      @directory = Dorfsys::Directory.load
      @firms_by_slug = Firm.where(dorfsys_slug: @directory.slugs).index_by(&:dorfsys_slug)
      @restaurants = @directory.restaurants.sort_by { [ @firms_by_slug.key?(_1["slug"]) ? 1 : 0, _1["slug"].to_s ] }
      @orphans = @directory.error ? Firm.none : Firm.where.not(dorfsys_slug: nil).where.not(dorfsys_slug: @directory.slugs).order(:name)
    end
  end
end
