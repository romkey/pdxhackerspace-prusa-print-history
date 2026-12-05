module KioskHelper
  # "2h 05m", "45m", "<1m". Mirrors formatTimeLeft in kiosk_controller.js, which keeps the
  # countdown ticking between broadcasts.
  def kiosk_time_left(seconds)
    return '<1m' if seconds < 60

    hours, minutes = (seconds / 60).divmod(60)
    return "#{minutes}m" if hours.zero?

    format('%<hours>dh %<minutes>02dm', hours: hours, minutes: minutes)
  end

  def kiosk_epoch_ms(time)
    (time.to_f * 1000).round
  end
end
