# The kiosk and print-clearing settings, mixed into Setting with `extend` so they read as
# Setting.kiosk_clear_location, Setting.clear_instructions, and so on.
module KioskSettings
  KEYS = %w[
    kiosk_clear_location clear_instructions kiosk_tile_styles
    screensaver_delay_minutes screensaver_duration_minutes screensaver_gap_minutes
  ].freeze

  # When every printer is idle: how long the board stays up before the first screensaver, how
  # long each screensaver runs, and how long the board shows between screensavers. Minutes.
  SCREENSAVER_TIMING_DEFAULTS = { delay: 1, duration: 1, gap: 1 }.freeze
  SCREENSAVER_MAX_MINUTES = 24 * 60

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

  SCREENSAVER_TIMING_DEFAULTS.each do |name, default|
    key = :"screensaver_#{name}_minutes"

    define_method(key) do
      minutes = fetch(key).to_i
      minutes.between?(1, SCREENSAVER_MAX_MINUTES) ? minutes : default
    end

    define_method(:"#{key}=") do |value|
      minutes = Integer(value.to_s.strip, 10, exception: false)
      set(key, minutes&.clamp(1, SCREENSAVER_MAX_MINUTES))
    end
  end

  # The screensaver timing in seconds, for kiosk_controller.js.
  def screensaver_timing
    SCREENSAVER_TIMING_DEFAULTS.keys.index_with { |name| public_send(:"screensaver_#{name}_minutes") * 60 }
  end
end
