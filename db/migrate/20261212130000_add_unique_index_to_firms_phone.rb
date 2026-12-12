# One live firm per phone number (#242). Deleted firms are left out, so a deleted firm never blocks
# its number on a new one; restoring it while the number is taken fails (Admin::FirmsController).
#
# Needs the data cleaned first, from /admin/firm_phones: the old phones rewritten into the
# normalized form, and every number listed under "أرقام مكررة" fixed. Otherwise this stops with a
# message saying which step is missing (counts only: migration logs must not carry phone numbers),
# and the deploy stops before the new code rolls out.
#
# CONCURRENTLY keeps firms writable while the index builds; it cannot run in a transaction.
class AddUniqueIndexToFirmsPhone < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  INDEX = "index_firms_on_phone_unique_live".freeze

  def up
    check_phones_are_clean!
    # A CONCURRENTLY build that failed halfway leaves an invalid index behind under this name.
    remove_index :firms, name: INDEX, algorithm: :concurrently, if_exists: true
    add_index :firms, :phone, unique: true, where: "deleted_at IS NULL", name: INDEX, algorithm: :concurrently
  end

  def down
    remove_index :firms, name: INDEX, algorithm: :concurrently, if_exists: true
  end

  private

  def check_phones_are_clean!
    # Spellings PhoneNumber rewrites: an Egyptian prefix, or anything but digits and a leading "+".
    unnormalized = select_value(<<~SQL.squish).to_i
      SELECT count(*) FROM firms
      WHERE phone IS NOT NULL
        AND (phone = '' OR phone LIKE '+20%' OR phone LIKE '00%' OR phone ~ '^20[0-9]{9,10}$'
             OR phone ~ '.[^0-9]' OR phone ~ '^[^0-9+]')
    SQL
    if unnormalized.positive?
      raise "#{unnormalized} firm phone(s) are not normalized yet. Rewrite them on /admin/firm_phones " \
            "(or `bin/rails firms:normalize_phones APPLY=1`), then deploy again."
    end

    duplicated = select_value(<<~SQL.squish).to_i
      SELECT count(*) FROM (
        SELECT phone FROM firms WHERE deleted_at IS NULL AND phone IS NOT NULL GROUP BY phone HAVING count(*) > 1
      ) shared
    SQL
    return if duplicated.zero?

    raise "#{duplicated} phone number(s) are shared by more than one live firm. Fix them under " \
          "\"أرقام مكررة\" on /admin/firm_phones (or `bin/rails firms:duplicate_phones`), then deploy again."
  end
end
