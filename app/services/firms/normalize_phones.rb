module Firms
  # Rewrites phones saved before Firm normalized them (PhoneNumber) into the normalized form,
  # deleted firms included. Shared by `bin/rails firms:normalize_phones` and the dashboard page
  # (/admin/firm_phones), so both list and write the same rows.
  #
  # A plain UPDATE (update_columns refuses soft-deleted rows): a rewritten number neither sends a
  # firm back to review nor touches updated_at. Safe to run again; a second run finds nothing.
  module NormalizePhones
    Change = Data.define(:firm, :from, :to)

    module_function

    # What a run would rewrite, oldest firm first.
    def changes
      Firm.with_deleted.where.not(phone: nil).find_each.filter_map do |firm|
        normalized = Firm.normalize_value_for(:phone, firm.phone)
        Change.new(firm:, from: firm.phone, to: normalized) unless normalized == firm.phone
      end
    end

    # Rewrites them; returns the changes made.
    def apply!
      changes.each { |change| Firm.unscoped.where(id: change.firm.id).update_all(phone: change.to) }
    end
  end
end
