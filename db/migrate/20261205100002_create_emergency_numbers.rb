class CreateEmergencyNumbers < ActiveRecord::Migration[8.1]
  DEFAULTS = [ [ "الإسعاف", "123" ], [ "الشرطة", "122" ], [ "المطافي", "180" ] ].freeze

  def up
    create_table :emergency_numbers do |t|
      t.string :name, null: false
      t.string :number, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :emergency_numbers, :number, unique: true

    # Production does not re-run the seeds, so the defaults ship with the table.
    now = Time.current
    rows = DEFAULTS.each_with_index.map { |(name, number), i| { name:, number:, position: i + 1, created_at: now, updated_at: now } }
    execute <<~SQL
      INSERT INTO emergency_numbers (name, number, position, created_at, updated_at) VALUES
      #{rows.map { |r| "(#{[ r[:name], r[:number], r[:position], r[:created_at], r[:updated_at] ].map { connection.quote(_1) }.join(", ")})" }.join(",\n")}
    SQL
  end

  def down
    drop_table :emergency_numbers
  end
end
