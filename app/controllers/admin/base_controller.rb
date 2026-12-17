module Admin
  # Base for all dashboard pages: Arabic, cookie session. Super admins reach every action. Admins
  # (reviewers) can read every page (READ_ACTIONS) but change nothing, except the actions a
  # controller opens to them with `allow_reviewers` (approving and rejecting submissions).
  class BaseController < ActionController::Base
    include Pagination
    include Filterable
    include BulkActions

    layout "admin"

    # Pages that only read. Admins see these everywhere; every other action is a write.
    READ_ACTIONS = %w[ index show ].freeze

    class_attribute :reviewer_actions, instance_writer: false, default: [].freeze
    class_attribute :owner_actions, instance_writer: false, default: [].freeze

    # Opens these extra actions to admins as well as super admins: the review queue.
    def self.allow_reviewers(*actions)
      self.reviewer_actions = (reviewer_actions + actions.map(&:to_s)).freeze
    end

    # Opens these actions to admins on records they own, under the same policy as the API
    # (FirmPolicy / ArticlePolicy: super admin or owner). `record` names the instance variable the
    # controller's loader sets, so declare this after that before_action: the ownership check is
    # added here and must run once the record is loaded.
    def self.allow_owners(*actions, record:)
      self.owner_actions = (owner_actions + actions.map(&:to_s)).freeze
      before_action(only: actions) { require_owner(instance_variable_get(record)) }
    end

    around_action :use_arabic
    before_action :require_admin
    before_action :require_super_admin

    helper_method :current_admin, :can_change?

    rescue_from ActiveRecord::RecordNotFound do
      redirect_to admin_root_path, alert: "العنصر غير موجود."
    end

    private

    # Admin filters get the admin allowlist tier.
    def filter_auth_object = current_admin

    def current_admin
      @current_admin ||= AdminSession.find_admin(session)
    end

    def require_admin
      return if current_admin

      # Someone between the password and the code, perhaps in another tab, goes back to that step.
      # Resetting here would drop the pending sign-in and the CSRF token their open form carries.
      if (pending = AdminSession.pending_reviewer(session))
        return redirect_to(pending.totp_enabled? ? new_admin_second_factor_path : new_admin_authenticator_path)
      end

      reset_session
      redirect_to admin_login_path, alert: "يجب تسجيل الدخول أولاً."
    end

    # An admin trying a write action is sent to the dashboard, which is always open to them, so
    # this never loops.
    def require_super_admin
      return if current_admin.super_admin?
      return if READ_ACTIONS.include?(action_name) || reviewer_actions.include?(action_name)
      return if owner_actions.include?(action_name) # require_owner checks once the record is loaded

      redirect_to admin_root_path, alert: "هذا الإجراء لمدير النظام فقط."
    end

    # An admin reaching an owner action on someone else's record is turned away like any write.
    def require_owner(record)
      query = action_name == "destroy" ? :destroy? : :update?
      return if Pundit.policy!(current_admin, record).public_send(query)

      redirect_to admin_root_path, alert: "هذا الإجراء لمدير النظام فقط."
    end

    # Whether to show edit / delete for a firm or article: super admins always, admins on their
    # own (the API's owner rule). Only for records with a Pundit policy.
    def can_change?(record)
      current_admin.super_admin? || Pundit.policy!(current_admin, record).update?
    end

    # Pagy keeps its own per-thread locale for the pager's labels; it is reset afterwards so a
    # Puma thread that next serves the API does not carry it over.
    def use_arabic(&action)
      Pagy::I18n.locale = "ar"
      I18n.with_locale(:ar, &action)
    ensure
      Pagy::I18n.locale = nil
    end

    # One association list on a tabbed show page (Admin::TabsHelper). Its own page keys keep
    # paging one tab from moving the others, and the links carry ?tab= so they come back to it.
    # Returns [pagy, records].
    def tab_pagy(scope, tab)
      query = pagination_request
      query = query.merge(params: query[:params].merge(Admin::TabsHelper::TAB_PARAM => tab.to_s))
      pagy(:offset, scope, request: query, limit: Pagination::DEFAULT_PER_PAGE,
                           client_limit: Pagination::MAX_PER_PAGE,
                           limit_key: "#{tab}_per_page", page_key: "#{tab}_page")
    end

    # Escaped ILIKE pattern for simple search boxes.
    def like(term)
      "%#{ActiveRecord::Base.sanitize_sql_like(term.to_s.strip)}%"
    end

    def destroy_and_redirect(record, path)
      if record.destroy
        redirect_to path, notice: "تم الحذف بنجاح."
      else
        redirect_to path, alert: record.errors.full_messages.to_sentence.presence || "لا يمكن حذف هذا العنصر."
      end
    end

    def restore_and_redirect(record, path)
      if record.recover
        redirect_to path, notice: "تمت استعادة السجل بنجاح."
      else
        redirect_to path, alert: record.errors.full_messages.to_sentence.presence || "فشلت عملية الاستعادة."
      end
    end

    def destroy_fully_and_redirect(record, path)
      if record.destroy_fully!
        redirect_to path, notice: "تم الحذف النهائي بنجاح."
      else
        redirect_to path, alert: "فشل الحذف النهائي."
      end
    end
  end
end
