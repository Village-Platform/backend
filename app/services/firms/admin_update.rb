module Firms
  # Updates a firm from the dashboard. Activating it or assigning a new owner promotes a regular
  # user in the same transaction as the firm update. An optional block runs inside the lock just
  # before the save (e.g. to apply opening hours). Tells the owner when the save made the firm active.
  class AdminUpdate
    def self.call(firm:, attributes:, editor: nil, &before_save) = new(firm:, attributes:, editor:, &before_save).call

    def initialize(firm:, attributes:, editor: nil, &before_save)
      @firm = firm
      @editor = editor
      @attributes = attributes
      @before_save = before_save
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
        else
          @before_save&.call(@firm)
          Firms::PromoteOwner.call(owner:) if (saved = @firm.save) && promote_owner
        end
      end
      Firms::NotifyActivated.call(firm: @firm, editor: @editor) if saved
      saved
    end
  end
end
