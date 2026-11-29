module Api
  module V1
    # Images of an article, one per request (at most ImageAttachments::MAX). Whoever may edit the
    # article may change them. Both actions answer with the whole article: a new image can send it back
    # to review (Articles::Update), and the app needs the new list.
    class ArticleAttachmentsController < BaseController
      include ImageUploadParam

      before_action :authenticate_user!
      before_action :set_article

      # POST /api/v1/articles/:article_id/attachments  multipart "file" (PNG/JPEG/WEBP, up to 4MB)
      def create
        authorize @article, :update?
        Articles::Update.call(article: @article, editor: current_user, image: image_upload(:file))
        render_record(@article, ArticleSerializer, status: :created, user: current_user)
      end

      # DELETE /api/v1/articles/:article_id/attachments/:id
      def destroy
        authorize @article, :update?
        @article.attachments.find(params[:id]).purge_later
        render_record(@article.reload, ArticleSerializer, user: current_user)
      end

      private

      def set_article
        @article = policy_scope(Article).find(params[:article_id])
      end
    end
  end
end
