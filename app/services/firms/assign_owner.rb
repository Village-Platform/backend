module Firms
  # Reassigns a firm from the dashboard. Regular users may be selected as owners; they become
  # firm admins atomically with the ownership change.
  class AssignOwner
    class InvalidOwner < StandardError; end

    def self.call(firm:, owner:) = new(firm:, owner:).call

    def initialize(firm:, owner:)
      @firm = firm
      @owner = owner
    end

    def call
      @firm.with_lock do
        @owner.lock!
        raise InvalidOwner if @owner.deleted? || !(@owner.user? || @owner.can_manage_firms?)

        @firm.update!(owner: @owner)
        Firms::PromoteOwner.call(owner: @owner)
      end
      @firm
    end
  end
end
