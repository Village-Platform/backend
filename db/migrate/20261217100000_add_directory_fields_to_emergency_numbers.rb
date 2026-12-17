# The emergency directory moves from the Android app to the dashboard: each number gets a section
# (category), filter tags, an icon key, an optional second number and whether it is one of the Home
# shortcuts. Production never runs the seeds, so the numbers the app shipped come with this migration
# (db/seeds/emergency_numbers.yml): a number already in the table only gets the new fields filled in.
class AddDirectoryFieldsToEmergencyNumbers < ActiveRecord::Migration[8.1]
  NEW_FIELDS = %w[category tags icon alternative_number show_on_home home_label].freeze

  def up
    change_table :emergency_numbers, bulk: true do |t|
      t.string :category, null: false, default: "other"
      t.string :tags, array: true, null: false, default: []
      t.string :icon, null: false, default: "phone"
      t.string :alternative_number
      t.boolean :show_on_home, null: false, default: false
      t.string :home_label
    end

    position = select_value("SELECT COALESCE(MAX(position), 0) FROM emergency_numbers").to_i
    now = Time.current
    YAML.load_file(Rails.root.join("db/seeds/emergency_numbers.yml")).each do |row|
      values = NEW_FIELDS.index_with { |field| sql_value(field, row[field]) }
      if select_value("SELECT 1 FROM emergency_numbers WHERE number = #{connection.quote(row["number"])}")
        execute "UPDATE emergency_numbers SET #{values.map { "#{_1} = #{_2}" }.join(", ")} " \
                "WHERE number = #{connection.quote(row["number"])}"
      else
        position += 1
        columns = { "name" => connection.quote(row["name"]), "number" => connection.quote(row["number"]), "position" => position,
                    "created_at" => connection.quote(now), "updated_at" => connection.quote(now) }.merge(values)
        execute "INSERT INTO emergency_numbers (#{columns.keys.join(", ")}) VALUES (#{columns.values.join(", ")})"
      end
    end
  end

  def down
    remove_columns :emergency_numbers, *NEW_FIELDS
  end

  private

  def sql_value(field, value)
    case field
    when "tags" then Array(value).empty? ? "'{}'::varchar[]" : "ARRAY[#{value.map { connection.quote(_1) }.join(", ")}]::varchar[]"
    when "show_on_home" then value ? "TRUE" : "FALSE"
    when "category" then connection.quote(value || "other")
    when "icon" then connection.quote(value || "phone")
    else value.blank? ? "NULL" : connection.quote(value)
    end
  end
end
