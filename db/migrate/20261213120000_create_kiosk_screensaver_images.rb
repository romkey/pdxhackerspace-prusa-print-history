# Pictures an admin uploads for the kiosk's screensaver, shown one at a time when every
# printer is idle. The file itself is an Active Storage attachment.
class CreateKioskScreensaverImages < ActiveRecord::Migration[8.1]
  def change
    create_table :kiosk_screensaver_images do |t|
      t.timestamps
    end
    add_index :kiosk_screensaver_images, :created_at
  end
end
