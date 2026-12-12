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

  # One-off: rewrites phones saved before Firm normalized them (PhoneNumber), deleted firms
  # included. Dry run unless APPLY=1; safe to re-run. A plain UPDATE (update_columns refuses
  # soft-deleted rows), so a rewritten number neither sends a firm back to review nor touches updated_at.
  desc "Rewrite firm phones into the normalized form (APPLY=1 to write)"
  task normalize_phones: :environment do
    apply = ENV["APPLY"] == "1"
    changed = 0

    Firm.with_deleted.where.not(phone: nil).find_each do |firm|
      normalized = Firm.normalize_value_for(:phone, firm.phone)
      next if normalized == firm.phone

      changed += 1
      puts "  ##{firm.id}  #{firm.phone.inspect} -> #{normalized.inspect}"
      Firm.unscoped.where(id: firm.id).update_all(phone: normalized) if apply
    end

    puts "#{apply ? "Rewrote" : "Would rewrite"} #{changed} firm phone(s)."
    puts "Dry run: nothing was written. Run again with APPLY=1." unless apply
  end
end
