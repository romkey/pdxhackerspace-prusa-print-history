# The last stuck filament detection check for a printer: what it answered and when, and the
# one-time token of a question still waiting for its answer over syslog.
class AddStuckFilamentCheckToPrinters < ActiveRecord::Migration[8.1]
  def change
    change_table :printers, bulk: true do |t|
      t.string :stuck_filament_detection
      t.datetime :stuck_filament_answered_at
      t.datetime :stuck_filament_asked_at
      t.string :stuck_filament_token
      t.index :stuck_filament_token, unique: true, where: 'stuck_filament_token IS NOT NULL'
    end
  end
end
