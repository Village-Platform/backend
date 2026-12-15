module Api
  module V1
    # PUT /api/v1/articles/:article_id/reaction { kind: like | love | pray } sets or changes the
    # user's reaction; DELETE removes it. Both answer with the article's new counts.
    class ArticleReactionsController < BaseController
      before_action :authenticate_user!
      before_action :set_article
      rate_limit to: 60, within: 1.minute, by: -> { current_user.id },
                 with: -> { render_error(:too_many_requests, "rate_limited") }

      def update
        authorize @article, :react?
        kind = params.require(:kind)
        raise ActionController::BadRequest, "unknown reaction" unless ArticleReaction.kinds.key?(kind)

        reaction = ArticleReaction.create_or_find_by!(user: current_user, article: @article) { _1.kind = kind }
        reaction.update!(kind:) unless reaction.kind == kind
        render_state
      end

      # Idempotent.
      def destroy
        current_user.article_reactions.where(article: @article).delete_all
        render_state
      end

      private

      def set_article
        @article = policy_scope(Article).find(params[:article_id])
      end

      def render_state
        engagement = Articles::Engagement.load([ @article ], current_user)
        reactions = engagement.reactions(@article.id)
        render json: { data: { article_id: @article.id, reactions:, reactions_count: reactions.values.sum,
                               my_reaction: engagement.my_reaction(@article.id) } }
      end
    end
  end
end
