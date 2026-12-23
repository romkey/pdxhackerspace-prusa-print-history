module PrinterLogsHelper
  SEVERITIES = %w[Emergency Alert Critical Error Warning Notice Information Debug].freeze

  def printer_log_chip(listing, label, active:, **changes)
    link_to label, printer_logs_path(listing.to_params(**changes)), class: ['filter-chip', { 'active' => active }]
  end

  def printer_log_severity(message)
    message.severity ? SEVERITIES[message.severity] : 'Unknown severity'
  end

  # Today's messages by the second, since they come in bursts; older ones with their date.
  def printer_log_time(time)
    zone_time = time.in_time_zone
    l(zone_time, format: zone_time.to_date == Time.zone.today ? :time_seconds : :month_day_seconds)
  end
end
