# Two single-column indexes that PgHero reports as duplicates: each column already leads a wider
# index with no WHERE clause, which serves the same lookups (foreign-key checks included):
#   firms (category_id)       -> firms (category_id, status)
#   subscriptions (user_id)   -> subscriptions (user_id, status, ends_at)
# Dropping them saves the write cost of maintaining both. CONCURRENTLY keeps the tables writable
# while the index goes, which needs to run outside the migration's transaction.
class RemoveRedundantFirmAndSubscriptionIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    remove_index :firms, :category_id, name: "index_firms_on_category_id",
                                       algorithm: :concurrently, if_exists: true
    remove_index :subscriptions, :user_id, name: "index_subscriptions_on_user_id",
                                           algorithm: :concurrently, if_exists: true
  end
end
