# Training topics a member needs to claim a print that uses this filament type, on top of
# whatever its printer requires (e.g. carbon fiber needs its own sign-off).
class AddRequiredTrainingToFilamentTypes < ActiveRecord::Migration[8.1]
  def change
    add_column :filament_types, :required_training, :string, array: true, default: [], null: false
  end
end
