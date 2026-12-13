# The kiosk and print-clearing settings, mixed into Setting with `extend` so they read as
# Setting.kiosk_clear_location, Setting.clear_instructions, and so on.
module KioskSettings
  KEYS = %w[kiosk_clear_location clear_instructions kiosk_tile_styles].freeze

  # Where the kiosk's "Clear to …" button says a cleared print goes, e.g. "Pickup shelf".
  def kiosk_clear_location
    fetch(:kiosk_clear_location)
  end

  def kiosk_clear_location=(value)
    set(:kiosk_clear_location, value.to_s.strip.presence)
  end

  # Shown wherever a print is cleared (the kiosk dialog and the print's clear form): where a
  # finished print goes, or how to take it off the bed.
  def clear_instructions
    fetch(:clear_instructions)
  end

  def clear_instructions=(value)
    set(:clear_instructions, value.to_s.strip.presence)
  end

  # Admin overrides of the kiosk tiles' colors and effects, by appearance (see
  # KioskTileStyles). Stored as JSON; blank means the defaults.
  def kiosk_tile_styles
    JSON.parse(fetch(:kiosk_tile_styles).presence || '{}')
  rescue JSON::ParserError
    {}
  end

  def kiosk_tile_styles=(value)
    styles = KioskTileStyles.sanitize(value)
    set(:kiosk_tile_styles, styles.presence&.to_json)
  end
end
