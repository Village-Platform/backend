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

  # One-off (#244): hands the firms imported under a staff account to the users registered with
  # their phone numbers (Firms::BackfillOwners; also on /admin/firm_owner_backfills).
  #   bin/rails firms:backfill_owners OWNER_ID=1           # dry run
  #   bin/rails firms:backfill_owners OWNER_ID=1 APPLY=1
  desc "Reassign a staff account's firms to the users with their phone numbers (OWNER_ID=, APPLY=1 to write)"
  task backfill_owners: :environment do
    apply = ENV["APPLY"] == "1"
    owner = User.find_by(id: ENV.fetch("OWNER_ID") { abort "Pass the system account's id: OWNER_ID=<id>" })
    abort "No user with id #{ENV["OWNER_ID"]}." unless owner

    begin
      backfill = Firms::BackfillOwners.new(system_owner: owner)
    rescue Firms::BackfillOwners::InvalidSystemOwner
      abort "User ##{owner.id} (#{owner.role}) is not a staff account; only an admin's or super admin's firms are reassigned."
    end

    if apply
      result = backfill.apply!
      matches, ambiguous = result.assigned, result.ambiguous
    else
      plan = backfill.plan
      matches, ambiguous = plan.matches, plan.ambiguous
    end

    matches.each do |match|
      promoted = match.promotes? ? "  (user -> firm_admin)" : ""
      puts "  ##{match.firm.id}  #{match.firm.name}  ->  user ##{match.user.id} #{match.user.name}#{promoted}"
    end
    puts "#{apply ? "Reassigned" : "Would reassign"} #{matches.size} firm(s) owned by ##{owner.id} #{owner.name}."
    if ambiguous.any?
      puts "Skipped #{ambiguous.size} firm(s) whose number matches more than one user:"
      ambiguous.each { |skip| puts "  ##{skip.firm.id}  #{skip.firm.name}  ->  users #{skip.users.map { "##{_1.id}" }.join(", ")}" }
    end
    if apply && result.failed.any?
      puts "Failed #{result.failed.size} firm(s):"
      result.failed.each { |firm, message| puts "  ##{firm.id}  #{firm.name}  —  #{message}" }
    end
    puts "#{plan.unmatched_count} firm(s) match no user and stay as they are." unless apply
    puts "Dry run: nothing was written. Run again with APPLY=1." unless apply
  end
end
