module Admin
  # Show pages split into tabs: the record's own fields first, then one tab per association.
  #
  #   <%= record_tabs do |t| %>
  #     <% t.tab :details, "التفاصيل" do %> ... <% end %>
  #     <% t.tab :firms, "الأنشطة", count: @firms_pagy.count do %> ... <% end %>
  #   <% end %>
  #
  # Every tab is a real link (`?tab=firms`), so the page works without JS and a tab can be
  # linked to. admin_tabs.js switches tabs in place and keeps the URL in step. All panels are
  # rendered; only the active one is visible.
  module TabsHelper
    TAB_PARAM = "tab".freeze

    class TabSet
      Tab = Struct.new(:key, :label, :count, :waiting, :body)

      attr_reader :tabs

      def initialize(view)
        @view = view
        @tabs = []
      end

      # `waiting:` marks a count that needs a reviewer (gold, like the sidebar's pending count).
      def tab(key, label, count: nil, waiting: false, &block)
        @tabs << Tab.new(key.to_s, label, count, waiting, @view.capture(&block))
        nil
      end

      # A belongs_to (or any single linked record): a summary card with a link to its own page.
      def record(key, label, record, empty: "لا يوجد")
        tab(key, label) { @view.render("admin/shared/tabs/record", record:, empty:) }
      end
    end

    def record_tabs(label: "أقسام السجل")
      set = TabSet.new(self)
      yield set
      tabs = set.tabs
      return "".html_safe if tabs.empty?

      active = tabs.map(&:key).include?(params[TAB_PARAM].to_s) ? params[TAB_PARAM].to_s : tabs.first.key

      nav = tag.div(class: "rtabs", role: "tablist", "aria-label": label, data: { record_tabs: true }) do
        safe_join(tabs.map { |tab| record_tab_link(tab, tab.key == active) })
      end
      panels = tabs.map do |tab|
        tag.section(tab.body, id: "panel-#{tab.key}", class: "rpanel", role: "tabpanel",
                              "aria-labelledby": "tab-#{tab.key}", tabindex: 0,
                              hidden: tab.key != active, data: { tab_panel: tab.key })
      end
      tag.div(safe_join([ nav, *panels ]), class: "rtabs-root")
    end

    # Pagination for one association inside a tab. Each list gets its own page keys, so paging
    # one tab leaves the others alone, and the links carry ?tab= so they land on the same tab.
    def tab_pagination(pagy, tab)
      render "admin/shared/pagination", pagy:, extra: { TAB_PARAM => tab.to_s }
    end

    # A link to any record an association can point at (polymorphic favorites, reactions,
    # comments), named the way its own page names it. Unknown or missing records read as text.
    def record_link(record)
      case record
      when nil then tag.span("—", class: "text-muted")
      when User then link_to(record.name, admin_user_path(record), class: "cell-main")
      when Firm then link_to(record.name, admin_firm_path(record), class: "cell-main")
      when Article then link_to(record.display_title, admin_article_path(record), class: "cell-main")
      when Listing then link_to(record.display_title, admin_listing_path(record), class: "cell-main")
      when Topic then link_to(record.name, admin_topic_path(record), class: "cell-main")
      else record.try(:name) || record.try(:title) || "#{record.model_name.human} ##{record.id}"
      end
    end

    # The rows a belongs_to tab shows for its record: enough to recognise it without leaving
    # the page, with its name linking to its own page.
    def record_summary(record)
      case record
      when User
        [ [ "الاسم", record_link(record) ], [ "الهاتف", tag.span(record.phone, class: "ltr") ],
          [ "الصلاحية", enum_badge(User, :role, record.role) ], [ "التوثيق", yes_no_badge(record.verified?) ],
          [ "تاريخ التسجيل", fmt_time(record.created_at) ] ]
      when Category
        [ [ "الاسم", link_to(record.name, admin_category_path(record), class: "cell-main") ],
          [ "الحالة", record.active ? badge("مفعّل", "green") : badge("معطّل") ], [ "الترتيب", record.position ] ]
      when ListingCategory
        [ [ "الاسم", tag.span(record.name, class: "cell-main") ] ]
      when Topic
        [ [ "الاسم", record_link(record) ], [ "المفتاح", tag.span(record.key, class: "ltr font-mono text-xs") ],
          [ "موضوع النظام", yes_no_badge(record.system?) ] ]
      when Article
        [ [ "العنوان", record_link(record) ], [ "النوع", enum_label(Article, :kind, record.kind) ],
          [ "المراجعة", enum_badge(Article, :review_status, record.review_status) ],
          [ "تاريخ النشر", fmt_time(record.published_at) ] ]
      when Firm
        [ [ "الاسم", record_link(record) ], [ "التصنيف", record.category.name ],
          [ "الحالة", enum_badge(Firm, :status, record.status) ] ]
      when Device
        [ [ "المنصة", link_to(record.platform, admin_device_path(record), class: "cell-main") ],
          [ "إصدار التطبيق", record.app_version.presence || "—" ], [ "آخر ظهور", fmt_time(record.last_seen_at) ] ]
      when NotificationCampaign
        [ [ "العنوان", link_to(record.title, admin_notification_campaign_path(record), class: "cell-main") ],
          [ "الحالة", enum_badge(NotificationCampaign, :status, record.status) ],
          [ "وقت الإرسال", fmt_time(record.scheduled_at) ] ]
      else
        [ [ "السجل", record_link(record) ] ]
      end
    end

    private

    def record_tab_link(tab, selected)
      count = unless tab.count.nil?
        tag.span(number_with_delimiter(tab.count, delimiter: ","),
                 class: [ "rtab-count", ("is-waiting" if tab.waiting && tab.count.to_i.positive?) ])
      end
      query = request.query_parameters.slice("q").merge(TAB_PARAM => tab.key)
      link_to safe_join([ tag.span(tab.label), count ].compact), "#{request.path}?#{query.to_query}",
              id: "tab-#{tab.key}", class: "rtab", role: "tab",
              "aria-selected": selected.to_s, "aria-controls": "panel-#{tab.key}",
              tabindex: (selected ? 0 : -1), data: { tab: tab.key }
    end
  end
end
