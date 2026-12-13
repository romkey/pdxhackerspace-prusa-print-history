# One picture for the kiosk screensaver (see kiosk_controller.js). Admins add, remove and pause
# them on the Kiosk settings page; only enabled ones are shown.
class KioskScreensaverImage < ApplicationRecord
  CONTENT_TYPES = %w[image/png image/jpeg image/gif image/webp].freeze
  MAX_BYTES = 20.megabytes
  # The kiosk is a Raspberry Pi: scale big photos down before it has to.
  DISPLAY_SIZE = [1200, 1200].freeze

  has_one_attached :image

  validate :image_is_a_picture

  scope :ordered, -> { order(:created_at, :id) }
  scope :enabled, -> { where(enabled: true) }

  def display_image
    image.variable? ? image.variant(resize_to_limit: DISPLAY_SIZE) : image
  end

  private

  def image_is_a_picture
    return errors.add(:image, 'must be attached') unless image.attached?
    return errors.add(:image, 'must be a PNG, JPEG, GIF or WebP') unless CONTENT_TYPES.include?(image.content_type)

    errors.add(:image, 'must be smaller than 20 MB') if image.byte_size > MAX_BYTES
  end
end
