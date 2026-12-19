# The rollout conditions of the old config/feature_flags.yml, as columns: a percent of signed-in users,
# and two compatibility limits (minimum app version, platforms). Expand-only.
class AddRolloutLimitsToFeatureFlags < ActiveRecord::Migration[8.1]
  def change
    add_column :feature_flags, :percent, :integer
    add_column :feature_flags, :min_app_version, :string
    add_column :feature_flags, :platforms, :string, array: true, default: [], null: false
    add_check_constraint :feature_flags, "percent IS NULL OR percent BETWEEN 0 AND 100", name: "feature_flags_percent_range"
  end
end
