# Everything the printers send over syslog, and what ties it to a printer: Prusa firmware
# identifies itself in syslog only by its MAC address.
class CreatePrinterSyslogMessages < ActiveRecord::Migration[8.1]
  def change
    change_table :printers, bulk: true do |t|
      t.string :syslog_mac
      t.string :stuck_filament_via
      t.index :syslog_mac, unique: true, where: 'syslog_mac IS NOT NULL'
    end

    create_table :printer_syslog_messages do |t|
      t.references :printer, foreign_key: { on_delete: :nullify }, index: false
      t.datetime :received_at, null: false
      t.string :source_ip
      t.string :mac
      t.integer :severity
      t.string :component
      t.text :text, null: false
      t.boolean :problem, null: false, default: false
      t.boolean :restarted, null: false, default: false
      t.integer :missed_before, null: false, default: 0

      t.index %i[printer_id received_at]
      t.index %i[mac received_at]
      t.index :received_at
      t.index :received_at, where: 'problem', name: 'index_printer_syslog_messages_on_problems'
    end
  end
end
