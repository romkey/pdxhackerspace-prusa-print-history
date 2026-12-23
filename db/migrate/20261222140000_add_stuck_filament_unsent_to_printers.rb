# Whether the last stuck filament check seems not to have reached the printer.
class AddStuckFilamentUnsentToPrinters < ActiveRecord::Migration[8.1]
  def change
    add_column :printers, :stuck_filament_unsent, :boolean, null: false, default: false
  end
end
