module Admin
  class FirmsController < BaseController
    before_action :set_firm, only: %i[show edit update destroy approve reject suspend restore destroy_fully toggle_verified]
    before_action :load_form_options, only: %i[new create edit update]
    allow_reviewers :index, :show, :approve, :reject, :bulk_approve
    allow_owners :edit, :update, :destroy, record: :@firm

    # Only a super admin moves a firm to another owner, sets its status or features it; an owner
    # editing their own firm changes its content only.
    SUPER_ADMIN_ONLY = %i[ owner_id status featured verified ].freeze

    def index
      scope = case params[:deleted]
      when "only" then Firm.only_deleted
      when "all" then Firm.with_deleted
      else Firm.all
      end

      scope = scope.includes(:category, :owner).order(created_at: :desc, id: :desc)
      scope = scope.where(status: params[:status]) if Firm.statuses.key?(params[:status])
      scope = scope.where(category_id: params[:category_id]) if params[:category_id].present?
      scope = scope.where("firms.name ILIKE ?", like(params[:q])) if params[:q].present?

      @categories = Category.ordered
      @deleted_count = Firm.only_deleted.count
      @firms, @meta = paginate(filter(scope))
      @visible_ids = Firm.visible.where(id: @firms.map(&:id)).pluck(:id).to_set
    end

    def show
      @visible = Firm.visible.exists?(@firm.id)
      @advertisements_pagy, @advertisements = tab_pagy(FirmAdvertisement.where(firm: @firm).order(:position, :id), :advertisements)
      @favorites_pagy, @favorites = tab_pagy(@firm.favorites.includes(:user).order(created_at: :desc), :favorites)
    end

    def new
      @firm = Firm.new(status: :active, owner: prefilled_owner || current_admin)
    end

    def create
      @firm = Firm.new(firm_params)
      if Firms::AdminCreate.call(firm: @firm) { |firm| hours_input&.apply(firm) }.persisted?
        redirect_to admin_firm_path(@firm), notice: "تم إضافة النشاط."
      else
        render :new, status: :unprocessable_content
      end
    rescue ActiveRecord::RecordInvalid
      render :new, status: :unprocessable_content
    end

    def edit; end

    def update
      if Firms::AdminUpdate.call(firm: @firm, attributes: firm_params, editor: current_admin) { |firm| hours_input&.apply(firm) }
        redirect_to admin_firm_path(@firm), notice: "تم حفظ التعديلات."
      else
        render :edit, status: :unprocessable_content
      end
    rescue ActiveRecord::RecordInvalid
      render :edit, status: :unprocessable_content
    end

    def destroy
      destroy_and_redirect(@firm, admin_firms_path)
    end

    def restore
      restore_and_redirect(@firm, admin_firm_path(@firm))
    end

    def destroy_fully
      destroy_fully_and_redirect(@firm, admin_firms_path)
    end

    # Same service as the API: records the reviewer and notifies the owner.
    def approve
      Firms::Review.approve(firm: @firm, reviewer: current_admin)
      redirect_back_or_to admin_firm_path(@firm), notice: "تم اعتماد النشاط."
    rescue Submissions::ReviewError
      redirect_back_or_to admin_firm_path(@firm), alert: "النشاط معتمد بالفعل."
    end

    def reject
      reason = params[:reason].to_s.strip
      return redirect_to admin_firm_path(@firm), alert: "يجب كتابة سبب الرفض." if reason.blank?

      Firms::Review.reject(firm: @firm, reviewer: current_admin, reason:)
      redirect_to admin_firm_path(@firm), notice: "تم رفض النشاط وإشعار صاحبه."
    rescue Submissions::ReviewError
      redirect_to admin_firm_path(@firm), alert: "تمت مراجعة هذا النشاط بالفعل."
    end

    # PATCH /admin/firms/:id/toggle_verified: the green verified badge in the apps (super admins).
    def toggle_verified
      @firm.update!(verified: !@firm.verified)
      redirect_back_or_to admin_firm_path(@firm), notice: @firm.verified ? "تم توثيق النشاط." : "تم إلغاء توثيق النشاط."
    end

    def suspend
      @firm.update!(status: :suspended)
      redirect_back_or_to admin_firm_path(@firm), notice: "تم إيقاف النشاط."
    end

    # PATCH /admin/firms/bulk_approve: the review queue in one go. Each firm goes through
    # Firms::Review like a single approval, so already-active firms and moderation suspensions
    # (for an admin) are skipped and counted.
    def bulk_approve
      bulk_apply(Firm.all, label: "اعتماد", fallback: admin_firms_path) do |firm|
        Firms::Review.approve(firm:, reviewer: current_admin)
        true
      rescue Submissions::ReviewError
        false
      end
    end

    # DELETE /admin/firms/bulk_destroy: moves the selected firms to the deleted list.
    def bulk_destroy
      bulk_destroy_in(Firm.all, fallback: admin_firms_path)
    end

    def bulk_restore
      bulk_restore_in(Firm.all, fallback: admin_firms_path(deleted: "only"))
    end

    private

    def set_firm
      @firm = Firm.with_deleted.find(params[:id])
    end

    def load_form_options
      @categories = Category.ordered
      @owners = User.order(:name)
    end

    # Reached from a user's page: "+ نشاط جديد" carries the owner so it is not picked twice.
    def prefilled_owner
      return if params[:owner_id].blank?

      @owners.find_by(id: params[:owner_id])
    end

    # The form's fields; an owner's own edit drops the super-admin-only ones.
    def firm_params
      permitted = params.require(:firm).permit(:name, :category_id, :owner_id, :status, :description, :phone, :whatsapp, :facebook_url,
                                               :address, :working_hours, :latitude, :longitude, :featured, :verified, :open_24h, :hours_note)
      current_admin.super_admin? ? permitted : permitted.except(*SUPER_ADMIN_ONLY)
    end

    # The week table in the form, as the API's `hours` list. Absent when the form has no table.
    def hours_input
      week = params.dig(:firm, :week)
      return unless week

      rows = FirmHour::DAYS.flat_map do |day|
        values = week[day.to_s] || {}
        next [ { day_of_week: day, is_closed: true } ] if values[:closed] == "1"

        (1..2).filter_map do |i|
          opens, closes = values[:"opens_at_#{i}"], values[:"closes_at_#{i}"]
          { day_of_week: day, opens_at: opens, closes_at: closes } if opens.present? || closes.present?
        end
      end
      Firms::HoursInput.new(hours: rows)
    end
  end
end
