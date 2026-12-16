# Subscriptions and plans are gone: support is now optional (AppSetting support_* keys). This drops
# the payment history for good, so it cannot be rolled back; restore from a backup if needed.
class DropSubscriptions < ActiveRecord::Migration[8.1]
  # Notification kinds 0-3 were subscription_approved/rejected/expiring/expired. The enum no longer
  # knows them, so their rows could not be loaded.
  SUBSCRIPTION_NOTIFICATION_KINDS = [ 0, 1, 2, 3 ].freeze

  def up
    # Payment screenshots: the attachment rows, then the blobs and their stored files.
    blob_ids = select_values(<<~SQL.squish)
      SELECT blob_id FROM active_storage_attachments WHERE record_type = 'Subscription'
    SQL
    execute "DELETE FROM active_storage_attachments WHERE record_type = 'Subscription'"
    ActiveStorage::Blob.where(id: blob_ids).find_each(&:purge) if blob_ids.any?

    execute "DELETE FROM notifications WHERE kind IN (#{SUBSCRIPTION_NOTIFICATION_KINDS.join(", ")})"
    execute "DELETE FROM feature_flags WHERE key = 'plans'"

    drop_table :subscriptions
    drop_table :subscription_plans
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
