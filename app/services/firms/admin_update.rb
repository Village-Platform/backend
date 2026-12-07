module Firms
  # Updates a firm from the dashboard. Activating it or assigning a new owner promotes a regular
  # user in the same transaction as the firm update.
  class AdminUpdate
    def self.call(firm:, attributes:) = new(firm:, attributes:).call

    def initialize(firm:, attributes:)
      @firm = firm
      @attributes = attributes
    end

    def call
      saved = false
      @firm.with_lock do
        was_active = @firm.active?
        old_owner_id = @firm.owner_id
        @firm.assign_attributes(@attributes)
        owner_assigned = @firm.owner_id != old_owner_id
        promote_owner = owner_assigned || (!was_active && @firm.active?)
        # Acquire the owner lock before saving a changed owner_id foreign key.
        owner = @firm.owner if promote_owner
        owner&.lock!

        if owner_assigned && owner&.deleted?
          @firm.errors.add(:owner_id, "لا يمكن تعيين حساب محذوف كمالك.")
        elsif (saved = @firm.save)
          Firms::PromoteOwner.call(owner:) if promote_owner
        end
      end
      saved
    end
  end
end
