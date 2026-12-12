module Firms
  # Give a regular user the firm-admin role when a dashboard operation makes them a firm owner.
  # Call inside the transaction that changes the firm so the two writes commit or roll back together.
  class PromoteOwner
    def self.call(owner:) = new(owner:).call

    def initialize(owner:)
      @owner = owner
    end

    def call
      @owner.with_lock do
        @owner.update!(role: :firm_admin) if @owner.user?
      end
      @owner
    end
  end
end
