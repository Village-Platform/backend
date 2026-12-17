module Admin
  class ArticlesController < BaseController
    before_action :set_article, only: %i[show edit update destroy approve reject restore destroy_fully]
    allow_reviewers :index, :show, :approve, :reject, :bulk_approve
    allow_owners :edit, :update, :destroy, record: :@article

    def index
      scope = case params[:deleted]
      when "only" then Article.only_deleted
      when "all" then Article.with_deleted
      else Article.all
      end

      scope = scope.includes(:author).order(Arel.sql("published_at DESC NULLS FIRST"), id: :desc)
      scope = scope.where(kind: params[:kind]) if Article.kinds.key?(params[:kind])
      scope = scope.where(review_status: params[:review_status]) if Article.review_statuses.key?(params[:review_status])
      scope = scope.where("articles.title ILIKE ?", like(params[:q])) if params[:q].present?

      @deleted_count = Article.only_deleted.count
      @articles, @meta = paginate(filter(scope))
    end

    def show
      @comments_pagy, @comments = tab_pagy(Comment.with_deleted.where(commentable: @article).includes(:user).order(created_at: :desc), :comments)
      @reactions_pagy, @reactions = tab_pagy(@article.reactions.includes(:user).order(created_at: :desc), :reactions)
      @favorites_pagy, @favorites = tab_pagy(@article.favorites.includes(:user).order(created_at: :desc), :favorites)
    end

    def new
      @article = Article.new(kind: :news, published_at: Time.current)
    end

    def create
      @article = current_admin.articles.build(article_params)
      if @article.save
        Articles::SyncPushCampaign.call(@article)
        redirect_to admin_articles_path, notice: "تم حفظ المقال."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      if @article.update(article_params)
        Articles::SyncPushCampaign.call(@article)
        redirect_to admin_articles_path, notice: "تم حفظ التعديلات."
      else
        render :edit, status: :unprocessable_content
      end
    end

    # Same service as the API: publishes (now, if no date was set), records the reviewer, schedules
    # the push campaign and notifies the author.
    def approve
      Articles::Review.approve(article: @article, reviewer: current_admin)
      redirect_back_or_to admin_article_path(@article), notice: "تم اعتماد الخبر ونشره."
    rescue Submissions::ReviewError
      redirect_back_or_to admin_article_path(@article), alert: "الخبر معتمد بالفعل."
    end

    def reject
      reason = params[:reason].to_s.strip
      return redirect_to admin_article_path(@article), alert: "يجب كتابة سبب الرفض." if reason.blank?

      Articles::Review.reject(article: @article, reviewer: current_admin, reason:)
      redirect_to admin_article_path(@article), notice: "تم رفض الخبر وإشعار كاتبه."
    rescue Submissions::ReviewError
      redirect_to admin_article_path(@article), alert: "تمت مراجعة هذا الخبر بالفعل."
    end

    def destroy
      destroy_and_redirect(@article, admin_articles_path)
    end

    def restore
      restore_and_redirect(@article, admin_article_path(@article))
    end

    def destroy_fully
      destroy_fully_and_redirect(@article, admin_articles_path)
    end

    # PATCH /admin/articles/bulk_approve: approves through Articles::Review one by one, so each
    # gets its push campaign and author notification; already-approved ones are skipped.
    def bulk_approve
      bulk_apply(Article.all, label: "اعتماد", fallback: admin_articles_path) do |article|
        Articles::Review.approve(article:, reviewer: current_admin)
        true
      rescue Submissions::ReviewError
        false
      end
    end

    # DELETE /admin/articles/bulk_destroy: moves the selected articles to the deleted list.
    def bulk_destroy
      bulk_destroy_in(Article.all, fallback: admin_articles_path)
    end

    def bulk_restore
      bulk_restore_in(Article.all, fallback: admin_articles_path(deleted: "only"))
    end

    private

    def set_article
      @article = Article.with_deleted.find(params[:id])
    end

    # The form's fields. Picking a topic sends a push to all its members, so only a super admin
    # sets it; an author editing their own article changes its content and date.
    def article_params
      permitted = params.require(:article).permit(:title, :body, :kind, :published_at, :notify_topic_id)
      current_admin.super_admin? ? permitted : permitted.except(:notify_topic_id)
    end
  end
end
