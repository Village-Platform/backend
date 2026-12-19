# Who gets a flag moves from config/feature_flags.yml into the table: a checkbox for everyone and a
# list of phone numbers (one per line). Expand-only, so the old pods keep working while it runs.
class AddAudienceToFeatureFlags < ActiveRecord::Migration[8.1]
  def up
    add_column :feature_flags, :for_everyone, :boolean, default: false, null: false
    add_column :feature_flags, :allowed_phones, :text

    # A flag the YAML file did not list was on for everyone once switched on: keep that.
    execute "UPDATE feature_flags SET for_everyone = TRUE WHERE key <> 'food_ordering'"
    # food_ordering's testers were user ids in the YAML file; they become their phone numbers.
    execute <<~SQL.squish
      UPDATE feature_flags SET allowed_phones = users.phone
      FROM users WHERE feature_flags.key = 'food_ordering' AND users.id = 157
    SQL
  end

  def down
    remove_column :feature_flags, :allowed_phones
    remove_column :feature_flags, :for_everyone
  end
end
