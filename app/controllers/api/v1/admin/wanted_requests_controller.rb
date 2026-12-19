module Api
  module V1
    module Admin
      # The review queue for wanted requests, like Admin::ListingsController for listings.
      class WantedRequestsController < BaseController
        before_action :authenticate_user!
        before_action :set_request, except: :index

        def index
          authorize WantedRequest, :review?
          status = params[:status].presence || "pending"
          raise ActionController::ParameterMissing, :status unless WantedRequest.statuses.key?(status)

          scope = WantedRequest.where(status:).includes(*WantedRequest::SERIALIZER_INCLUDES, :owner).order(:created_at, :id)
          records, meta = paginate(scope)
          render json: { data: records.map { render_admin(_1) }, meta: meta.merge(rejection_reasons: WantedRequests::Review::PRESET_REASONS) }
        end

        def show
          render json: { data: render_admin(@request) }
        end

        def approve
          WantedRequests::Review.approve(request: @request, reviewer: current_user)
          show
        end

        def reject
          WantedRequests::Review.reject(request: @request, reviewer: current_user, reason: params.require(:reason))
          show
        end

        private

        def set_request
          @request = WantedRequest.find(params[:id])
          authorize @request, :review?
        end

        def render_admin(request)
          WantedRequestSerializer.render(request, user: current_user).merge(
            owner: { id: request.owner.id, name: request.owner.name, phone: request.owner.phone },
            rejection_reason: request.rejection_reason,
            reviewed_at: request.reviewed_at
          )
        end
      end
    end
  end
end
