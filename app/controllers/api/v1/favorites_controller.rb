module Api
  module V1
    # POST / DELETE /api/v1/<favoritables>/:id/favorite (route concern :favoritable). Answers
    # { "<type>_id": id, "is_favorite": bool }, e.g. listing_id: the contract the shipped apps use
    # for listings, kept for firms and articles.
    class FavoritesController < BaseController
      # The route's parent param, and the model it names.
      PARENTS = { listing_id: Listing, firm_id: Firm, article_id: Article }.freeze

      before_action :authenticate_user!
      before_action :set_parent_key
      rate_limit to: 30, within: 1.minute, by: -> { current_user.id },
                 with: -> { render_error(:too_many_requests, "rate_limited") }

      def create
        record = policy_scope(@model).find(params[@key])
        authorize record, :favorite?
        Favorite.create_or_find_by!(user: current_user, favoritable: record)
        render_state(record.id, true)
      end

      # Idempotent, and works after the record has been hidden or deleted.
      def destroy
        current_user.favorites.where(favoritable_type: @model.polymorphic_name, favoritable_id: params[@key]).delete_all
        render_state(params[@key].to_i, false)
      end

      private

      def set_parent_key
        @key, @model = PARENTS.find { |param, _| params.key?(param) }
        raise ActiveRecord::RecordNotFound unless @model
      end

      def render_state(id, favorite)
        render json: { data: { @key => id, is_favorite: favorite } }
      end
    end
  end
end
