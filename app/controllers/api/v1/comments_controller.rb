module Api
  module V1
    # Comments under any commentable (route concern :commentable): anyone who can open the parent
    # reads them, oldest first; writing needs the parent policy's `comment?`; the author edits, the
    # author or a reviewer deletes (CommentPolicy). Each comment carries `can` for those controls.
    #
    # To open comments on another model, see Commentable.
    class CommentsController < BaseController
      PER_PAGE = 30
      # The route's parent param, and the model it names.
      PARENTS = { article_id: Article }.freeze

      before_action :authenticate_user!, except: :index
      before_action :set_commentable
      before_action :set_comment, only: %i[ update destroy ]
      rate_limit to: 10, within: 1.minute, only: :create, by: -> { current_user.id },
                 with: -> { render_error(:too_many_requests, "rate_limited") }

      # GET /api/v1/articles/:article_id/comments
      def index
        scope = @commentable.comments.includes(user: { avatar_attachment: :blob }).oldest_first
        records, meta = paginate(scope, per_page: PER_PAGE)
        render_collection(records, meta, CommentSerializer, user: current_user)
      end

      # POST /api/v1/articles/:article_id/comments { body }
      def create
        authorize @commentable, :comment?
        comment = @commentable.comments.create!(user: current_user, body: params.require(:body))
        render_record(comment, CommentSerializer, status: :created, user: current_user)
      end

      # PATCH /api/v1/articles/:article_id/comments/:id { body }
      def update
        authorize @comment
        @comment.update!(body: params.require(:body))
        render_record(@comment, CommentSerializer, user: current_user)
      end

      # DELETE /api/v1/articles/:article_id/comments/:id (soft delete)
      def destroy
        authorize @comment
        @comment.destroy!
        head :no_content
      end

      private

      # Through the parent's policy scope: no comments of a record the user cannot open.
      def set_commentable
        key, model = PARENTS.find { |param, _| params.key?(param) }
        raise ActiveRecord::RecordNotFound unless model

        @commentable = policy_scope(model).find(params[key])
      end

      def set_comment
        @comment = @commentable.comments.find(params[:id])
      end
    end
  end
end
