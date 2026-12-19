module Admin
  # مطلوب: reviewing what residents ask for, through the same service as the admin API.
  class WantedRequestsController < BaseController
    before_action :set_request, only: %i[show destroy approve reject]
    allow_reviewers :index, :show, :destroy, :approve, :reject, :bulk_approve, :bulk_destroy

    def index
      scope = WantedRequest.includes(:owner, category: :parent).order(created_at: :desc, id: :desc)
      scope = scope.where(status: params[:status]) if WantedRequest.statuses.key?(params[:status])
      scope = scope.where("wanted_requests.title ILIKE ?", like(params[:q])) if params[:q].present?

      @requests, @meta = paginate(scope)
    end

    def show; end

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

    def set_request
      @request = WantedRequest.find(params[:id])
    end
  end
end
