module Admin
  # Row action menus and bulk selection for the dashboard's index tables.
  module ActionsHelper
    # One ⋯ button per row that opens its actions, so the table keeps one narrow column however
    # many actions a row has. A native <details>: it opens without JS; admin_actions.js only lifts
    # it out of the table's scroll box and closes it on an outside click or Escape.
    def row_actions(label: "إجراءات", &block)
      tag.details(class: "row-menu", data: { row_menu: true }) do
        safe_join([
          tag.summary(icon(:more, size: 16), class: "btn btn-ghost btn-sm row-menu-toggle",
                      title: label, "aria-label": label),
          tag.div(capture(&block), class: "row-menu-list")
        ])
      end
    end

    # A menu entry that opens a page (view, edit).
    def row_link(label, path, icon_name)
      link_to path, class: "row-menu-item" do
        safe_join([ icon(icon_name, size: 16), label ])
      end
    end

    # A menu entry that changes something (approve, suspend, delete). `confirm` opens the shared
    # dialog first; `danger` paints it red there and in the menu.
    def row_button(label, path, icon_name, method:, confirm: nil, confirm_detail: nil, danger: false)
      form_options = confirm ? { data: { confirm:, confirm_detail: }.compact } : {}
      button_to path, method:, class: [ "row-menu-item", ("is-danger" if danger) ],
                      form: form_options do
        safe_join([ icon(icon_name, size: 16), label ])
      end
    end

    # The bar above a table whose buttons act on the checked rows. The checkboxes live in the
    # table, outside this form, and join it through their form= attribute.
    def bulk_bar(id, &block)
      tag.form(id:, action: request.path, method: "post", class: "bulk-bar",
               data: { bulk_bar: true }) do
        safe_join([
          # A disabled first submit button: Enter in a field of the bar (the owner picker) must not
          # submit it, since the form's own action is just this page and every real action is a
          # button's formaction.
          button_tag("", type: "submit", disabled: true, hidden: true, "aria-hidden": true, tabindex: -1),
          hidden_field_tag(:authenticity_token, form_authenticity_token, id: nil),
          tag.span(safe_join([ tag.span("0", data: { bulk_count: true }), " محدد" ]),
                   class: "bulk-count"),
          capture(&block)
        ])
      end
    end

    # One button in the bulk bar. Each picks its own route (formaction) and verb (_method), so
    # one form carries approve and delete without JS.
    def bulk_button(label, path, icon_name, method:, confirm:, danger: false)
      button_tag(type: "submit", name: "_method", value: method, formaction: path,
                 class: [ "btn btn-sm", (danger ? "btn-danger" : "btn-ghost") ],
                 data: { confirm:, bulk_action: true }) do
        safe_join([ icon(icon_name, size: 16), label ])
      end
    end

    # The header checkbox that checks every row of the table tied to bulk form `form_id`.
    def bulk_check_all(form_id)
      tag.input(type: "checkbox", class: "bulk-check", "aria-label": "تحديد الكل",
                data: { bulk_all: form_id })
    end

    # A row's checkbox; `label` names the row for screen readers.
    def bulk_check(record, form_id, label:)
      tag.input(type: "checkbox", name: "ids[]", value: record.id, form: form_id,
                class: "bulk-check", "aria-label": "تحديد #{label}", data: { bulk_item: form_id })
    end
  end
end
