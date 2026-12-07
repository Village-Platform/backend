module Firms
  # Creates a firm directly from the admin dashboard. An active firm gives a regular owner the
  # firm-admin role; pending firms remain submissions and do not change the owner's role.
  class AdminCreate
    def self.call(firm:) = new(firm:).call

    def initialize(firm:)
      @firm = firm
    end

    def call
      Firm.transaction do
        # Lock before checking eligibility and inserting the foreign key. This also serializes
        # concurrent active creates for one owner without an incompatible lock upgrade.
        owner = @firm.owner
        owner&.lock!

        if owner&.deleted?
          @firm.errors.add(:owner_id, "لا يمكن تعيين حساب محذوف كمالك.")
        elsif @firm.save
          Firms::PromoteOwner.call(owner:) if @firm.active?
        end
      end
      @firm
    end
  end
end
