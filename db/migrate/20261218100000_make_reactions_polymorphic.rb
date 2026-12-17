# article_reactions becomes reactions, on any Reactable model (articles now; firms and listings
# later). Rows keep their ids; every existing one is an article's. A polymorphic column cannot
# carry a foreign key, so the cascade from articles is replaced by Reactable's hard-delete callback;
# the one from users stays.
#
# Zero downtime (expand / contract): pods still running the old code during the rollout read and
# write `article_reactions`, so it stays as a view over the article rows of `reactions` (simple
# enough for PostgreSQL to write through), and reactable_type keeps the default "Article" that such
# writes need. A migration in a later release drops both, once no old pod is left.
class MakeReactionsPolymorphic < ActiveRecord::Migration[8.1]
  def up
    remove_foreign_key :article_reactions, :articles
    remove_index :article_reactions, %i[ user_id article_id ]
    remove_index :article_reactions, %i[ article_id kind ]

    rename_table :article_reactions, :reactions
    rename_column :reactions, :article_id, :reactable_id
    add_column :reactions, :reactable_type, :string, null: false, default: "Article"

    add_index :reactions, %i[ user_id reactable_type reactable_id ], unique: true, name: "index_reactions_uniqueness"
    # Per-page counts group by record and kind.
    add_index :reactions, %i[ reactable_type reactable_id kind ], name: "index_reactions_on_reactable_and_kind"

    execute <<~SQL
      CREATE VIEW article_reactions AS
        SELECT id, user_id, reactable_id AS article_id, kind, created_at, updated_at
        FROM reactions WHERE reactable_type = 'Article'
    SQL
  end

  def down
    execute "DROP VIEW IF EXISTS article_reactions"
    remove_index :reactions, name: "index_reactions_on_reactable_and_kind"
    remove_index :reactions, name: "index_reactions_uniqueness"
    execute "DELETE FROM reactions WHERE reactable_type <> 'Article'"
    remove_column :reactions, :reactable_type
    rename_column :reactions, :reactable_id, :article_id
    rename_table :reactions, :article_reactions

    add_index :article_reactions, %i[ user_id article_id ], unique: true
    add_index :article_reactions, %i[ article_id kind ]
    add_foreign_key :article_reactions, :articles, on_delete: :cascade
  end
end
