module KioskHelper
  # "2h 05m", "45m", "<1m". Mirrors formatTimeLeft in kiosk_controller.js, which keeps the
  # countdown ticking between broadcasts.
  def kiosk_time_left(seconds)
    return '<1m' if seconds < 60

    hours, minutes = (seconds / 60).divmod(60)
    return "#{minutes}m" if hours.zero?

    format('%<hours>dh %<minutes>02dm', hours: hours, minutes: minutes)
  end

  def kiosk_tile_classes(tile)
    classes = ['kiosk-tile', "kiosk-tile--#{tile.state}", tile.style.css_class].compact
    classes << 'kiosk-tile--claim-enforced' if tile.claim_enforced?
    classes << 'kiosk-tile--unclaimed-done' if tile.unclaimed_done?
    classes << 'kiosk-tile--clearable' if tile.clearable?
    classes.join(' ')
  end

  # The screensaver's pictures, as URLs the page can load (see kiosk_controller.js).
  def kiosk_screensaver_urls
    KioskScreensaverImage.enabled.ordered.with_attached_image.map { |image| url_for(image.display_image) }
  end

  def kiosk_epoch_ms(time)
    (time.to_f * 1000).round
  end
end
