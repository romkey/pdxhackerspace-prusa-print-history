# Per-printer overrides of the automatic filament list: a rule always allows or always bans
# one filament type on one printer, whatever the printer's hardened nozzle / ventilation say.
class CreatePrinterFilamentRules < ActiveRecord::Migration[8.1]
  def change
    create_table :printer_filament_rules do |t|
      t.references :printer, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :filament_type, null: false, foreign_key: { on_delete: :cascade }, index: true
      t.boolean :allowed, null: false
      t.timestamps
    end
    add_index :printer_filament_rules, %i[printer_id filament_type_id], unique: true
  end
end
