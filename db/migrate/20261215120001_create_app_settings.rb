# Values the apps read from GET /api/v1/app_config and super admins edit in the dashboard: the
# optional support accounts, the contact links and the minimum Android version.
class CreateAppSettings < ActiveRecord::Migration[8.1]
  def up
    create_table :app_settings do |t|
      t.string :key, null: false
      t.text :value
      t.timestamps
    end
    add_index :app_settings, :key, unique: true
    add_check_constraint :app_settings, "key ~ '^[a-z][a-z0-9_]*$'", name: "app_settings_key_format"

    # Keep the accounts the apps showed for subscription payments: they become the support accounts.
    now = connection.quote(Time.current)
    { "support_instapay" => ENV["INSTAPAY_ADDRESS"], "support_vodafone_cash" => ENV["VODAFONE_CASH_NUMBER"] }.each do |key, value|
      next if value.blank?

      execute <<~SQL.squish
        INSERT INTO app_settings (key, value, created_at, updated_at)
        VALUES (#{connection.quote(key)}, #{connection.quote(value.strip)}, #{now}, #{now})
      SQL
    end
  end

  def down
    drop_table :app_settings
  end
end
