module Admin
  # طلبات الشراء والإيجار (wanted requests): reviewing what residents ask for, through the same service as the admin API.
  class WantedRequestsController < BaseController
    before_action :set_request, only: %i[show edit update destroy approve reject republish mark_closed]
    allow_reviewers :index, :show, :destroy, :approve, :reject, :bulk_approve, :bulk_destroy

    def index
      scope = WantedRequest.includes(:owner, category: :parent).order(created_at: :desc, id: :desc)
      scope = scope.where(status: params[:status]) if WantedRequest.statuses.key?(params[:status])
      scope = scope.where("wanted_requests.title ILIKE ?", like(params[:q])) if params[:q].present?

      @requests, @meta = paginate(scope)
    end

    def show; end

    # What a reviewer may set right: the text, the type, the deal and the budget. No review and no
    # notification.
    def edit
      @categories = types
    end

    def update
      @categories = types
      @request.assign_attributes(request_params)
      if @request.category_id_changed? && @categories.exclude?(@request.category)
        @request.errors.add(:category, :inclusion)
      end
      if @request.errors.none? && @request.save
        redirect_to admin_wanted_request_path(@request), notice: "تم حفظ التعديلات على الطلب."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def republish
      moderate(:republish, "تم نشر الطلب لمدة #{ArabicText.digits(MarketSettings.wanted_request_days)} يوماً.")
    end

    def mark_closed = moderate(:close, "تم قفل الطلب.")

    def destroy
      WantedRequests::Review.remove(request: @request, reviewer: current_admin)
      redirect_to admin_wanted_requests_path, notice: "تم حذف الطلب."
    end

    def approve
      WantedRequests::Review.approve(request: @request, reviewer: current_admin)
      redirect_back_or_to admin_wanted_request_path(@request), notice: "تم نشر الطلب وإشعار صاحبه."
    rescue Submissions::ReviewError
      redirect_back_or_to admin_wanted_request_path(@request), alert: "الطلب ليس بانتظار المراجعة."
    end

    def reject
      reason = [ params[:preset], params[:reason] ].map { _1.to_s.strip }.compact_blank.join(" — ")
      return redirect_to admin_wanted_request_path(@request), alert: "يجب اختيار أو كتابة سبب الرفض." if reason.blank?

      WantedRequests::Review.reject(request: @request, reviewer: current_admin, reason:)
      redirect_to admin_wanted_request_path(@request), notice: "تم رفض الطلب وإشعار صاحبه."
    rescue Submissions::ReviewError
      redirect_to admin_wanted_request_path(@request), alert: "لا يمكن رفض الطلب في حالته الحالية."
    end

    def bulk_approve
      bulk_apply(WantedRequest.all, label: "نشر", fallback: admin_wanted_requests_path) do |request|
        WantedRequests::Review.approve(request:, reviewer: current_admin)
        true
      rescue Submissions::ReviewError
        false
      end
    end

    def bulk_destroy
      bulk_apply(WantedRequest.all, label: "حذف", fallback: admin_wanted_requests_path) do |request|
        WantedRequests::Review.remove(request:, reviewer: current_admin)
        true
      end
    end

    private

    def moderate(action, notice)
      WantedRequests::Moderate.public_send(action, @request)
      redirect_back_or_to admin_wanted_request_path(@request), notice:
    rescue Listings::StateError
      redirect_back_or_to admin_wanted_request_path(@request), alert: "لا يمكن تنفيذ هذا الإجراء على الطلب في حالته الحالية."
    end

    def types = ListingCategory.real_estate.where.not(parent_id: nil).ordered

    def request_params
      params.require(:wanted_request).permit(:title, :details, :category_id, :deal_type, :budget_max)
    end

    def set_request
      @request = WantedRequest.find(params[:id])
    end
  end
end
