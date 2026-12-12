module Firms
  # Firms that share a phone number, which must be fixed by hand before the unique index on
  # firms.phone can be added (#242). Read-only: an admin decides which firm keeps the number and
  # edits or deletes the others. Shared by `bin/rails firms:duplicate_phones` and the dashboard
  # (/admin/firm_phones).
  #
  # Numbers are compared normalized (PhoneNumber), so the report is right before or after
  # Firms::NormalizePhones has run. Deleted firms are left out: the index will cover live firms only,
  # so a deleted firm never blocks the same number on a new one.
  module DuplicatePhones
    Group = Data.define(:phone, :firms)

    module_function

    # Groups of two or more firms per number, by number; each group's firms oldest first.
    def groups
      Firm.where.not(phone: nil).includes(:category, :owner).order(:id).to_a
          .group_by { |firm| Firm.normalize_value_for(:phone, firm.phone) }
          .filter_map { |phone, firms| Group.new(phone:, firms:) if phone && firms.size > 1 }
          .sort_by(&:phone)
    end
  end
end
