module ErrorHandling
  extend ActiveSupport::Concern

  included do
    rescue_from ActiveRecord::RecordNotFound do
      render_error(:not_found, "not_found")
    end

    rescue_from ActiveRecord::RecordInvalid do |e|
      render_error(:unprocessable_content, "validation_failed", details: e.record.errors.to_hash(true))
    end

    # Race on a unique index (e.g. the same record submitted twice at once).
    rescue_from ActiveRecord::RecordNotUnique do
      render_error(:conflict, "duplicate")
    end

    rescue_from Submissions::ReviewError do
      render_error(:unprocessable_content, "already_reviewed")
    end

    # The cap on submissions waiting for review.
    rescue_from Submissions::LimitError do |e|
      render_error(:forbidden, e.code, **e.interpolations)
    end

    rescue_from Listings::StateError do |e|
      render_error(:unprocessable_content, e.code)
    end

    rescue_from Listings::StateError do |e|
      render_error(:unprocessable_content, e.code)
    end

    rescue_from ActionController::ParameterMissing do |e|
      render_error(:bad_request, "bad_request", details: { param: e.param })
    end

    rescue_from Devices::OwnershipError do
      render_error(:forbidden, "forbidden")
    end

    # DorfSys (food ordering) unreachable, refusing our key, or over its limits: nothing the app can
    # fix, so one answer. Declared before NotFound, which rescue_from then checks first.
    rescue_from Dorfsys::Error do |e|
      Rails.logger.warn("[Dorfsys] #{e.class}: #{e.message}")
      render_error(:service_unavailable, "ordering_unavailable")
    end

    rescue_from Dorfsys::NotFound do
      render_error(:not_found, "not_found")
    end

    rescue_from Pundit::NotAuthorizedError do
      current_user ? render_error(:forbidden, "forbidden") : render_error(:unauthorized, "unauthorized")
    end
  end

  private

  # Consistent error shape:
  # { "error": { "code": "not_found", "message": "...", "details": {...} } }
  def render_error(status, code, details: nil, **interpolations)
    Observability::Metrics.increment(:api_errors, code:, status: Rack::Utils.status_code(status))
    body = { code:, message: I18n.t("errors.api.#{code}", **interpolations) }
    body[:details] = details if details.present?
    render json: { error: body }, status:
  end
end
