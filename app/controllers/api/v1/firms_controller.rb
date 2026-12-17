module Api
  module V1
    class FirmsController < BaseController
      before_action :authenticate_user!, except: %i[index show]
      before_action :set_firm, only: %i[show update destroy approve reject]

      # GET /api/v1/firms?category_id=1&q=pharmacy&mine=true
      # GET /api/v1/categories/:category_id/firms
      #
      # Lists show only visible firms, to everyone. The policy scope still decides what a user may
      # open: owners and reviewers reach pending / suspended firms through show, owners list all of
      # their own with mine=true, and reviewers list the firms waiting for review with review=pending.
      def index
        scope = policy_scope(Firm).includes(:hours, category: { icon_image_attachment: :blob }, attachments_attachments: :blob,
                                            owner: { avatar_attachment: :blob })
                                .order(:name, :id)
        scope = if params[:mine].present? && current_user
          scope.where(owner_id: current_user.id)
        elsif params[:review] == "pending" && current_user&.reviewer?
          scope.pending
        elsif params[:sort] == "random"
          # Home's featured row asks for a fresh sample (page 1 only). Never the default: a paged
          # list in random order repeats and skips firms between pages.
          scope.visible.reorder(Arel.sql("RANDOM()"))
        else
          scope.visible
        end
        scope = scope.where(category_id: params[:category_id]) if params[:category_id].present?
        scope = scope.search(params[:q]) if params[:q].present?
        scope = scope.open_now if ActiveModel::Type::Boolean.new.cast(params[:open_now])
        scope = scope.featured if ActiveModel::Type::Boolean.new.cast(params[:featured])
        scope = scope.within(**bounding_box) if bounding_box
        scope = ads_first(scope) if category_browse?
        scope = filter(scope)

        records, meta = paginate(scope)
        render_collection(records, meta, FirmSerializer, user: current_user,
                                                         favorite_ids: Favorite.ids_for(current_user, records),
                                                         advertised_ids: advertised_ids(records))
      end

      def show
        authorize @firm
        render_record(@firm, FirmSerializer, user: current_user)
      end

      # Goes live or waits for review depending on the author (Firms::Create): 403
      # too_many_pending past the review cap.
      def create
        authorize Firm
        firm = Firms::Create.call(author: current_user, attributes: permitted_attributes(Firm))
        render_record(firm, FirmSerializer, status: :created, user: current_user)
      end

      # An owner's edit of an active firm may send it back for review (Firms::Update).
      def update
        authorize @firm
        Firms::Update.call(firm: @firm, editor: current_user, attributes: permitted_attributes(@firm))
        render_record(@firm, FirmSerializer, user: current_user)
      end

      def destroy
        authorize @firm
        @firm.destroy!
        head :no_content
      end

      # PATCH /api/v1/firms/:id/approve
      def approve
        authorize @firm, :review?
        Firms::Review.approve(firm: @firm, reviewer: current_user)
        render_record(@firm, FirmSerializer, user: current_user)
      end

      # PATCH /api/v1/firms/:id/reject { reason }
      def reject
        authorize @firm, :review?
        Firms::Review.reject(firm: @firm, reviewer: current_user, reason: params.require(:reason))
        render_record(@firm, FirmSerializer, user: current_user)
      end

      private

      # Browsing one or more categories (?category_id=, /categories/:id/firms or f[category_id_in]),
      # not an owner's or a reviewer's list nor Home's random sample: where firm ads show.
      def category_browse?
        return false if params[:mine].present? || params[:review].present? || params[:sort] == "random"

        conditions = filter_conditions
        params[:category_id].present? || conditions["category_id_in"].present? || conditions["category_id_eq"].present?
      end

      # Firms with an active ad (FirmAdvertisement) first, in the ads' order, then the list's own
      # order. One active ad per firm (unique index), so the join never repeats a firm. An explicit
      # f[s] sort replaces this order (Filterable), and then nothing is marked as an ad.
      def ads_first(scope)
        scope.joins("LEFT JOIN firm_advertisements ads ON ads.firm_id = firms.id AND ads.active = TRUE")
             .reorder(Arel.sql("ads.id IS NULL, ads.position, ads.id DESC, firms.name, firms.id"))
      end

      # The firms of this page shown first as ads, for the apps' «إعلان» tag.
      def advertised_ids(records)
        return Set.new unless category_browse? && filter_object.sorts.empty?

        FirmAdvertisement.active.where(firm_id: records.map(&:id)).pluck(:firm_id).to_set
      end

      def set_firm
        @firm = policy_scope(Firm).includes(:hours).find(params[:id])
      end

      # The map's visible area: all four bounds, or none.
      def bounding_box
        keys = %i[ min_lat max_lat min_lng max_lng ]
        return @bounding_box = nil if keys.none? { params[_1].present? }
        raise ActionController::ParameterMissing, keys.find { params[_1].blank? } if keys.any? { params[_1].blank? }

        @bounding_box ||= keys.to_h { |key| [ key, Float(params[key].to_s) ] }
      rescue ArgumentError
        raise ActionController::ParameterMissing, :bounding_box
      end
    end
  end
end
