module Firms
  # Creates a firm directly from the admin dashboard. An active firm gives a regular owner the
  # firm-admin role; pending firms remain submissions and do not change the owner's role.
  # An optional block runs inside the transaction just before the save (e.g. to apply opening hours).
  class AdminCreate
    def self.call(firm:, &before_save) = new(firm:, &before_save).call

    def initialize(firm:, &before_save)
      @firm = firm
      @before_save = before_save
    end

    def call
      Firm.transaction do
        # Lock before checking eligibility and inserting the foreign key. This also serializes
        # concurrent active creates for one owner without an incompatible lock upgrade.
        owner = @firm.owner
        owner&.lock!

        if owner&.deleted?
          @firm.errors.add(:owner_id, "لا يمكن تعيين حساب محذوف كمالك.")
        else
          @before_save&.call(@firm)
          Firms::PromoteOwner.call(owner:) if @firm.save && @firm.active?
        end
      end
      @firm
    end
  end
end
