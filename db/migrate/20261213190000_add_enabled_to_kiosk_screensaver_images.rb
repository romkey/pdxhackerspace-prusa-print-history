# Lets an admin take a screensaver picture out of rotation without deleting it.
class AddEnabledToKioskScreensaverImages < ActiveRecord::Migration[8.1]
  def change
    add_column :kiosk_screensaver_images, :enabled, :boolean, null: false, default: true
    add_index :kiosk_screensaver_images, :enabled
  end
end
