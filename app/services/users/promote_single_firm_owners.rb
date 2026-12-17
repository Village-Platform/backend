module Users
  # Gives the firm-admin role to regular users who own exactly one live firm (deleted firms do not
  # count). Admins and super admins are never touched. Shared by `bin/rails users:promote_single_firm_owners`
  # and the dashboard page (/admin/firm_owner_roles), so both list and write the same rows.
  # Safe to run again: promoted users no longer have the `user` role.
  module PromoteSingleFirmOwners
    module_function

    # Users a run would promote, oldest first.
    def candidates
      User.user.where(id: Firm.group(:owner_id).having("COUNT(*) = 1").select(:owner_id))
          .includes(:firms).order(:id)
    end

    # Promotes them; returns the users promoted.
    def apply!
      candidates.to_a.each { |user| user.update!(role: :firm_admin) }
    end
  end
end
