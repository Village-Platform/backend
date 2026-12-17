module Api
  module V1
    # GET /api/v1/firms/:firm_id/menu: the DorfSys menu of a firm that takes food orders, sizes and
    # extras included (DorfsysMenuSerializer). Guests may browse; placing an order needs sign-in.
    #
    # 404 unless the firm is listed (Dorfsys::Availability: the flag on, the firm visible and linked,
    # its restaurant opted in), whether or not it is open now: `accepting_orders` says if it can take
    # an order. With DorfSys down the restaurant list is empty, so that is a 404 too; 503
    # ordering_unavailable is for a listed restaurant whose menu can't be read. Cached 60s, here and
    # by DorfSys; a repeat with If-None-Match gets 304.
    class FirmMenusController < BaseController
      def show
        firm = policy_scope(Firm).find(params[:firm_id])
        authorize firm, :show?
        restaurant = Dorfsys::Availability.restaurant_for(firm) or raise ActiveRecord::RecordNotFound

        menu = Dorfsys::Menus.fetch(firm.dorfsys_slug)
        expires_in Dorfsys::Menus::TTL, public: false
        return unless stale?(etag: [ firm.id, menu.etag, restaurant["accepting_orders"], restaurant["open_now"] ])

        render json: { data: DorfsysMenuSerializer.render(firm:, restaurant:, menu: menu.data) }
      end
    end
  end
end
