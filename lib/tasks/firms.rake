namespace :firms do
  # One-off: reads the free-text working_hours into structured hours. Dry run unless APPLY=1.
  # Firms that already have structured hours (or are marked 24h) are skipped, so it is safe to re-run.
  # The text column is left alone; the firms it could not read are listed for an admin to fix.
  desc "Parse free-text working hours into structured hours (APPLY=1 to write)"
  task parse_working_hours: :environment do
    apply = ENV["APPLY"] == "1"
    parsed = []
    unparsed = []

    Firm.where.not(working_hours: [ nil, "" ]).where(open_24h: false).where.missing(:hours).find_each do |firm|
      result = Firms::WorkingHoursParser.parse(firm.working_hours)
      if result.nil?
        unparsed << firm
        next
      end

      parsed << firm
      next unless apply

      Firm.transaction do
        firm.update_columns(open_24h: true) if result.open_24h
        result.rows.each { |row| firm.hours.create!(row) }
      end
    end

    puts "#{apply ? "Migrated" : "Would migrate"} #{parsed.size} firm(s)."
    puts "Could not read #{unparsed.size} firm(s); set their hours from /admin/firms/<id>/edit:" if unparsed.any?
    unparsed.each { |firm| puts "  ##{firm.id}  #{firm.name}  —  #{firm.working_hours.inspect}" }
    puts "Dry run: nothing was written. Run again with APPLY=1." unless apply
  end

  # One-off: rewrites phones saved before Firm normalized them (Firms::NormalizePhones; the same
  # run is on the dashboard at /admin/firm_phones). Dry run unless APPLY=1; safe to re-run.
  desc "Rewrite firm phones into the normalized form (APPLY=1 to write)"
  task normalize_phones: :environment do
    apply = ENV["APPLY"] == "1"
    changes = apply ? Firms::NormalizePhones.apply! : Firms::NormalizePhones.changes

    changes.each { |change| puts "  ##{change.firm.id}  #{change.from.inspect} -> #{change.to.inspect}" }
    puts "#{apply ? "Rewrote" : "Would rewrite"} #{changes.size} firm phone(s)."
    puts "Dry run: nothing was written. Run again with APPLY=1." unless apply
  end

  # Lists live firms sharing a phone number (Firms::DuplicatePhones; also on /admin/firm_phones).
  # Read-only. Every group must be fixed before the unique index on firms.phone can be added.
  desc "List firms that share a phone number"
  task duplicate_phones: :environment do
    groups = Firms::DuplicatePhones.groups

    groups.each do |group|
      puts "#{group.phone}  (#{group.firms.size} firms)"
      group.firms.each { |firm| puts "  ##{firm.id}  #{firm.name}  [#{firm.status}]  #{firm.phone.inspect}" }
    end
    puts groups.empty? ? "No duplicate firm phones." : "#{groups.size} duplicated number(s); fix them from /admin/firm_phones."
  end
end

namespace :users do
  # One-off: users who own exactly one firm become firm admins (also on the dashboard at
  # /admin/firm_owner_roles). Dry run unless APPLY=1; safe to re-run.
  desc "Make users with exactly one firm firm_admin (APPLY=1 to write)"
  task promote_single_firm_owners: :environment do
    apply = ENV["APPLY"] == "1"
    users = apply ? Users::PromoteSingleFirmOwners.apply! : Users::PromoteSingleFirmOwners.candidates

    users.each { |user| puts "  ##{user.id}  #{user.name}" }
    puts "#{apply ? "Promoted" : "Would promote"} #{users.size} user(s) to firm_admin."
    puts "Dry run: nothing was written. Run again with APPLY=1." unless apply
  end
end
