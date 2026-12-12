module Firms
  # One-off (#244): the team imported firms under a staff account; this hands each one to the user
  # who has since registered with the firm's phone number. Shared by `bin/rails firms:backfill_owners`
  # and the dashboard (/admin/firm_owner_backfills), so both preview and write the same rows.
  #
  # - Only live firms owned by `system_owner`, a staff account (admin or super admin) named
  #   explicitly by the operator, are looked at. Firms of real users are never touched.
  # - A firm goes to the one non-staff user (user or firm_admin, not deleted) whose phone matches
  #   the firm's, both compared normalized (PhoneNumber), through Firms::AssignOwner: the owner
  #   change and the user's promotion to firm_admin commit together.
  # - A number matching two or more such users is ambiguous: nobody gets the firm.
  # Safe to run again: a reassigned firm no longer belongs to `system_owner`.
  class BackfillOwners
    Match = Data.define(:firm, :user) do
      def promotes? = user.user?
    end
    Skip = Data.define(:firm, :users)

    # Preview: what would be reassigned, the ambiguous firms, and how many firms match nobody.
    Plan = Data.define(:matches, :ambiguous, :unmatched_count)
    # Outcome of a run: what was reassigned and what failed (firm => message).
    Result = Data.define(:assigned, :failed, :ambiguous)

    class InvalidSystemOwner < ArgumentError; end

    def self.plan(system_owner:) = new(system_owner:).plan
    def self.apply!(system_owner:) = new(system_owner:).apply!

    def initialize(system_owner:)
      raise InvalidSystemOwner, "the system account must be a staff account" unless system_owner&.reviewer? && !system_owner.deleted?

      @system_owner = system_owner
    end

    def plan
      matches = []
      ambiguous = []
      unmatched = 0
      users = users_by_phone

      candidate_firms.each do |firm|
        found = users[PhoneNumber.normalize(firm.phone)]
        if found.nil? then unmatched += 1
        elsif found.size > 1 then ambiguous << Skip.new(firm:, users: found)
        else matches << Match.new(firm:, user: found.first)
        end
      end

      Plan.new(matches:, ambiguous:, unmatched_count: unmatched)
    end

    def apply!
      current = plan
      assigned = []
      failed = {}

      current.matches.each do |match|
        # Someone may have reassigned it from the dashboard since the plan was made.
        next unless Firm.where(id: match.firm.id, owner_id: @system_owner.id).exists?

        Firms::AssignOwner.call(firm: match.firm, owner: match.user)
        assigned << match
      rescue Firms::AssignOwner::InvalidOwner, ActiveRecord::RecordInvalid => e
        failed[match.firm] = e.is_a?(ActiveRecord::RecordInvalid) ? e.record.errors.full_messages.to_sentence : "invalid owner"
      end

      Result.new(assigned:, failed:, ambiguous: current.ambiguous)
    end

    private

    def candidate_firms
      Firm.where(owner_id: @system_owner.id).where.not(phone: [ nil, "" ]).includes(:category).order(:id)
    end

    # Non-staff, live users by normalized phone. User phones are stored as typed (digits and "+"),
    # so they are normalized here, the same way as firm phones.
    def users_by_phone
      User.not_deleted.where(role: %i[ user firm_admin ]).to_a
          .group_by { |user| PhoneNumber.normalize(user.phone) }
          .except(nil)
    end
  end
end
