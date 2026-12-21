# Tracks a camera that stopped answering: when the failures began, and the automatic
# service log problem opened for it, so it can be resolved when the camera comes back.
class AddCameraHealthToPrinters < ActiveRecord::Migration[8.1]
  def change
    add_column :printers, :camera_failing_since, :datetime
    add_reference :printers, :camera_issue, foreign_key: { to_table: :service_entries, on_delete: :nullify },
                                            index: true
  end
end
