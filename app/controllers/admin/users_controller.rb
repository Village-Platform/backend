module Admin
  class UsersController < BaseController
    before_action :set_user, only: %i[show edit update destroy restore destroy_fully toggle_verified]

    def index
      scope = case params[:deleted]
      when "only" then User.only_deleted
      when "all" then User.with_deleted
      else User.all
      end

      scope = scope.order(created_at: :desc, id: :desc)
      scope = scope.where(role: params[:role]) if User.roles.key?(params[:role])
      if params[:q].present?
        scope = scope.where("users.name ILIKE :q OR users.phone ILIKE :q OR users.email ILIKE :q", q: like(params[:q]))
      end

      @deleted_count = User.only_deleted.count
      @users, @meta = paginate(filter(scope))
    end

    def show
      @firms_pagy, @firms = tab_pagy(@user.firms.with_deleted.includes(:category).order(:name), :firms)
      @visible_ids = Firm.visible.where(id: @firms.map(&:id)).pluck(:id).to_set
      @articles_pagy, @articles = tab_pagy(@user.articles.with_deleted.order(created_at: :desc), :articles)
      @listings_pagy, @listings = tab_pagy(@user.listings.with_deleted.includes(:category).order(created_at: :desc), :listings)
      @devices_pagy, @devices = tab_pagy(@user.devices.order(last_seen_at: :desc, id: :desc), :devices)
      @notifications_pagy, @notifications = tab_pagy(@user.notifications.order(created_at: :desc, id: :desc), :notifications)
      @subscriptions_pagy, @subscriptions = tab_pagy(@user.topic_subscriptions.includes(:topic).order(created_at: :desc), :topics)
      @favorites_pagy, @favorites = tab_pagy(@user.favorites.includes(:favoritable).order(created_at: :desc), :favorites)
      @reactions_pagy, @reactions = tab_pagy(@user.reactions.includes(:reactable).order(created_at: :desc), :reactions)
      @comments_pagy, @comments = tab_pagy(Comment.with_deleted.where(user: @user).includes(:commentable).order(created_at: :desc), :comments)
      @reports_pagy, @reports = tab_pagy(@user.listing_reports.includes(:listing).order(created_at: :desc), :reports)
      @owners = User.where.not(id: @user.id).order(:name)
      @attachable_firms = Firm.includes(:owner).where.not(owner_id: @user.id).order(:name)
    end

    def new
      @user = User.new
    end

    def create
      @user = User.new(user_params)
      if @user.save
        redirect_to admin_user_path(@user), notice: "تم إضافة المستخدم."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      attrs = user_params
      attrs = attrs.except(:password) if attrs[:password].blank? # keep the current password

      if @user == current_admin && attrs[:role].present? && attrs[:role] != "super_admin"
        @user.errors.add(:role, "لا يمكنك إزالة صلاحيتك بنفسك")
        return render :edit, status: :unprocessable_content
      end

      if @user.update(attrs)
        # A new password revokes the admin's sessions; keep this one, the one that changed it.
        AdminSession.remember_token_version(session, @user) if @user == current_admin
        redirect_to admin_user_path(@user), notice: "تم حفظ التعديلات."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      if @user == current_admin
        redirect_to admin_users_path, alert: "لا يمكنك حذف حسابك الشخصي."
        return
      end

      destroy_and_redirect(@user, admin_users_path)
    end

    # PATCH /admin/users/:id/toggle_verified: the gold verified badge in the apps (super admins).
    def toggle_verified
      @user.update!(verified: !@user.verified)
      redirect_back_or_to admin_user_path(@user), notice: @user.verified ? "تم توثيق الحساب." : "تم إلغاء توثيق الحساب."
    end

    def restore
      restore_and_redirect(@user, admin_user_path(@user))
    end

    def destroy_fully
      if @user == current_admin
        redirect_to admin_users_path, alert: "لا يمكنك حذف حسابك الشخصي."
        return
      end

      destroy_fully_and_redirect(@user, admin_users_path)
    end

    # DELETE /admin/users/bulk_destroy. The signed-in admin is never in scope, as with the
    # single delete, so selecting yourself counts as one that could not be deleted.
    def bulk_destroy
      bulk_destroy_in(User.where.not(id: current_admin.id), fallback: admin_users_path)
    end

    def bulk_restore
      bulk_restore_in(User.all, fallback: admin_users_path(deleted: "only"))
    end

    private

    def set_user
      @user = User.with_deleted.find(params[:id])
    end

    def user_params
      params.require(:user).permit(:name, :phone, :email, :role, :verified, :password)
    end
  end
end
