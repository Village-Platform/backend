module Api
  module V1
    # PUT /api/v1/<reactables>/:id/reaction { kind: like | love | pray } sets or changes the user's
    # reaction; DELETE removes it (route concern :reactable). Both answer with the record's new
    # counts, its id under "<type>_id": article_id, the contract the shipped apps use.
    #
    # To open reactions on another model, see Reactable.
    class ReactionsController < BaseController
      # The route's parent param, and the model it names.
      PARENTS = { article_id: Article }.freeze

      before_action :authenticate_user!
      before_action :set_reactable
      rate_limit to: 60, within: 1.minute, by: -> { current_user.id },
                 with: -> { render_error(:too_many_requests, "rate_limited") }

      def update
        authorize @reactable, :react?
        kind = params.require(:kind)
        raise ActionController::BadRequest, "unknown reaction" unless Reaction.kinds.key?(kind)

        reaction = Reaction.create_or_find_by!(user: current_user, reactable: @reactable) { _1.kind = kind }
        reaction.update!(kind:) unless reaction.kind == kind
        render_state
      end

      # Idempotent.
      def destroy
        current_user.reactions.where(reactable: @reactable).delete_all
        render_state
      end

      private

      # Through the parent's policy scope: no reacting to a record the user cannot open.
      def set_reactable
        @key, model = PARENTS.find { |param, _| params.key?(param) }
        raise ActiveRecord::RecordNotFound unless model

        @reactable = policy_scope(model).find(params[@key])
      end

      def render_state
        summary = Reactions::Summary.load([ @reactable ], current_user)
        counts = summary.counts(@reactable.id)
        render json: { data: { @key => @reactable.id, reactions: counts, reactions_count: counts.values.sum,
                               my_reaction: summary.mine(@reactable.id) } }
      end
    end
  end
end
