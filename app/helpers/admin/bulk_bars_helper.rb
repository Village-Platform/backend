module Admin
  # One definition of what can be done to the checked rows of each model's table. The model's
  # index page and every show-page tab that lists the same model render the same bar, so a firm
  # offers the same bulk actions wherever it is listed. Each action mirrors a row's own action
  # and is shown only to whoever may run that row action.
  #
  #   <%= model_bulk_bar(:firms, "firms-bulk") %>
  #   <%= model_bulk_bar(:firms, "tab-firms-bulk") { extra controls for this page } %>
  #
  # Kinds whose rows have no action (comments, reactions, favorites, reports, subscriptions) get
  # the bar with its count only.
  module BulkBarsHelper
    def model_bulk_bar(kind, form_id, deleted: false, topic: nil, extra: nil, &block)
      buttons = bulk_buttons_for(kind, deleted:, topic:)
      extra ||= capture(&block) if block
      bulk_bar(form_id) { safe_join([ extra, *buttons ].compact) }
    end

    private

    def bulk_buttons_for(kind, deleted:, topic:)
      super_admin = current_admin.super_admin?

      case kind.to_sym
      when :firms
        if deleted
          [ (bulk_button("استعادة المحدد", bulk_restore_admin_firms_path, :restore, method: :patch,
                         confirm: "استعادة الأنشطة المحددة؟") if super_admin) ]
        else
          [ bulk_button("اعتماد المحدد", bulk_approve_admin_firms_path, :check, method: :patch,
                        confirm: "اعتماد الأنشطة المحددة؟"),
            (bulk_button("حذف المحدد", bulk_destroy_admin_firms_path, :trash, method: :delete, danger: true,
                         confirm: "نقل الأنشطة المحددة إلى المحذوفات؟") if super_admin) ]
        end
      when :articles
        if deleted
          [ (bulk_button("استعادة المحدد", bulk_restore_admin_articles_path, :restore, method: :patch,
                         confirm: "استعادة المقالات المحددة؟") if super_admin) ]
        else
          [ bulk_button("اعتماد المحدد", bulk_approve_admin_articles_path, :check, method: :patch,
                        confirm: "اعتماد المقالات المحددة؟"),
            (bulk_button("حذف المحدد", bulk_destroy_admin_articles_path, :trash, method: :delete, danger: true,
                         confirm: "نقل المقالات المحددة إلى المحذوفات؟") if super_admin) ]
        end
      when :users
        return [] unless super_admin

        if deleted
          [ bulk_button("استعادة المحدد", bulk_restore_admin_users_path, :restore, method: :patch,
                        confirm: "استعادة الحسابات المحددة؟") ]
        else
          [ bulk_button("حذف المحدد", bulk_destroy_admin_users_path, :trash, method: :delete, danger: true,
                        confirm: "نقل المستخدمين المحددين إلى المحذوفات؟") ]
        end
      when :listings
        if deleted
          return [ (bulk_button("استعادة المحدد", bulk_restore_admin_listings_path, :restore, method: :patch,
                                confirm: "استعادة الإعلانات المحددة؟") if super_admin) ].compact
        end

        [ bulk_button("نشر المحدد", bulk_approve_admin_listings_path, :check, method: :patch,
                      confirm: "نشر الإعلانات المحددة في السوق؟"),
          bulk_button("حذف المحدد", bulk_destroy_admin_listings_path, :trash, method: :delete, danger: true,
                      confirm: "حذف الإعلانات المحددة من السوق نهائيًا؟") ]
      when :wanted_requests
        [ bulk_button("نشر المحدد", bulk_approve_admin_wanted_requests_path, :check, method: :patch,
                      confirm: "نشر الطلبات المحددة في «طلبات الشراء والإيجار»؟"),
          bulk_button("حذف المحدد", bulk_destroy_admin_wanted_requests_path, :trash, method: :delete, danger: true,
                      confirm: "حذف الطلبات المحددة نهائيًا؟") ]
      when :devices
        [ (bulk_button("حذف المحدد", bulk_destroy_admin_devices_path, :trash, method: :delete, danger: true,
                       confirm: "حذف الأجهزة المحددة؟") if super_admin) ]
      when :notifications
        [ (bulk_button("حذف المحدد", bulk_destroy_admin_notifications_path, :trash, method: :delete, danger: true,
                       confirm: "حذف الإشعارات المحددة؟") if super_admin) ]
      when :categories
        return [] unless super_admin

        [ bulk_button("تفعيل المحدد", bulk_activate_admin_categories_path, :check, method: :patch,
                      confirm: "تفعيل التصنيفات المحددة؟"),
          bulk_button("تعطيل المحدد", bulk_deactivate_admin_categories_path, :close, method: :patch,
                      confirm: "تعطيل التصنيفات المحددة؟"),
          bulk_button("حذف المحدد", bulk_destroy_admin_categories_path, :trash, method: :delete, danger: true,
                      confirm: "حذف التصنيفات المحددة؟") ]
      when :listing_categories
        return [] unless super_admin

        [ bulk_button("إظهار المحدد", bulk_activate_admin_listing_categories_path, :check, method: :patch,
                      confirm: "إظهار الأقسام المحددة في التطبيق؟"),
          bulk_button("إخفاء المحدد", bulk_deactivate_admin_listing_categories_path, :close, method: :patch,
                      confirm: "إخفاء الأقسام المحددة من التطبيق؟"),
          bulk_button("حذف المحدد", bulk_destroy_admin_listing_categories_path, :trash, method: :delete, danger: true,
                      confirm: "حذف الأقسام المحددة؟ أقسام العقارات والأقسام التي فيها إعلانات لا تُحذف.") ]
      when :listing_reports
        [ (bulk_button("تجاهل المحدد", bulk_destroy_admin_listing_reports_path, :trash, method: :delete, danger: true,
                       confirm: "تجاهل البلاغات المحددة وحذفها؟") if super_admin) ]
      when :feature_flags
        return [] unless super_admin

        [ bulk_button("تفعيل المحدد", bulk_enable_admin_feature_flags_path, :check, method: :patch,
                      confirm: "تفعيل الميزات المحددة؟"),
          bulk_button("إيقاف المحدد", bulk_disable_admin_feature_flags_path, :close, method: :patch,
                      confirm: "إيقاف الميزات المحددة؟"),
          bulk_button("حذف المحدد", bulk_destroy_admin_feature_flags_path, :trash, method: :delete, danger: true,
                      confirm: "حذف الميزات المحددة؟") ]
      when :topics
        [ (bulk_button("حذف المحدد", bulk_destroy_admin_topics_path, :trash, method: :delete, danger: true,
                       confirm: "حذف المواضيع المحددة؟") if super_admin) ]
      when :topic_members
        [ (bulk_button("إزالة المحدد من الموضوع", bulk_destroy_admin_topic_members_path(topic), :trash,
                       method: :delete, danger: true, confirm: "إزالة الأعضاء المحددين من الموضوع؟") if super_admin) ]
      when :notification_campaigns
        [ (bulk_button("إلغاء المحدد", bulk_cancel_admin_notification_campaigns_path, :close, method: :patch,
                       confirm: "إلغاء الحملات المحددة؟ لن تُرسل") if super_admin) ]
      when :emergency_numbers
        [ (bulk_button("حذف المحدد", bulk_destroy_admin_emergency_numbers_path, :trash, method: :delete,
                       danger: true, confirm: "حذف الأرقام المحددة؟") if super_admin) ]
      when :home_banners
        [ (bulk_button("حذف المحدد", bulk_destroy_admin_home_banners_path, :trash, method: :delete,
                       danger: true, confirm: "حذف الإعلانات المحددة؟") if super_admin) ]
      when :firm_advertisements
        [ (bulk_button("حذف المحدد", bulk_destroy_admin_firm_advertisements_path, :trash, method: :delete,
                       danger: true, confirm: "حذف إعلانات المحلات المحددة؟") if super_admin) ]
      else
        [] # comments, reactions, favorites, reports, subscriptions: selection and count only
      end.compact
    end
  end
end
