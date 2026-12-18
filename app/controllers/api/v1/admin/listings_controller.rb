module Api
  module V1
    module Admin
      class ListingsController < BaseController
        before_action :authenticate_user!
        before_action :set_listing, except: :index

        def index
          authorize Listing, :review?
          status = params[:status].presence || "pending"
          raise ActionController::ParameterMissing, :status unless Listing.statuses.key?(status)

          scope = Listing.where(status:).includes(*Listing::SERIALIZER_INCLUDES, :owner, :reports)
                         .order(:created_at, :id)
          records, meta = paginate(scope)
          render json: { data: records.map { AdminListingSerializer.render(_1) },
                         meta: meta.merge(rejection_reasons: Listings::Review::PRESET_REASONS) }
        end

        def show
          render_record(@listing, AdminListingSerializer)
        end

        def approve
          Listings::Review.approve(listing: @listing, reviewer: current_user)
          render_record(@listing, AdminListingSerializer)
        end

        def reject
          Listings::Review.reject(listing: @listing, reviewer: current_user, reason: params.require(:reason))
          render_record(@listing, AdminListingSerializer)
        end

        def destroy
          Listings::Review.remove(listing: @listing, reviewer: current_user)
          head :no_content
        end

        # PATCH /admin/listings/:id/inspection { is_inspected: true|false } — "تمت المعاينة".
        def inspection
          # require would refuse `false` as blank.
          raise ActionController::ParameterMissing, :is_inspected unless params.key?(:is_inspected)

          value = ActiveModel::Type::Boolean.new.cast(params[:is_inspected])
          @listing.update!(is_inspected: value)
          render_record(@listing, AdminListingSerializer)
        end

        private

        def set_listing
          @listing = Listing.find(params[:id])
          authorize @listing, :review?
        end
      end
    end
  end
end
