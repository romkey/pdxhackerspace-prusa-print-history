class PrinterShowPresenter
  attr_reader :printer

  def initialize(printer)
    @printer = printer
  end

  delegate :current_job, to: :printer

  def display_job
    current_job || printer.jobs.recent.first
  end

  def job_section_label
    return 'Current job' if current_job
    return 'Previous job' if display_job

    'Current job'
  end

  def recent_jobs
    printer.jobs.recent.includes(:owner).limit(10)
  end

  def events
    return JobEvent.none unless display_job

    display_job.events.recent.includes(photo_attachment: :blob)
  end

  def timeline
    return unless display_job

    JobTimeline.new(display_job, events: display_job.events.ordered.to_a)
  end

  def photos
    return unless display_job

    JobPhotosPresenter.new(display_job)
  end

  def telemetry_readings
    display_job&.telemetry_readings&.ordered || TelemetryReading.none
  end

  def latest_reading
    telemetry_readings.last
  end

  def tools
    display_job&.tools&.order(:tool_index) || Tool.none
  end

  def reported_tools
    heads = printer.printer_heads.order(:tool_index).to_a
    return heads if heads.any?

    if current_job&.tools&.any?
      current_job.tools.order(:tool_index).to_a
    else
      latest_tools_from_history
    end
  end

  def head_labels
    reported_tools.map(&:label).join(' · ')
  end

  def latest_tools_from_history
    printer.jobs.recent.includes(:tools).detect { |job| job.tools.any? }&.tools&.sort_by(&:tool_index) || []
  end

  def chart_series
    JobTelemetryCharts.series_for(telemetry_readings.to_a, job: display_job)
  end

  def chart_options
    JobTelemetryCharts.chart_options(display_job)
  end

  def live_tool_temps
    latest_reading&.tool_temps || {}
  end

  def latest_photo
    return @latest_photo if defined?(@latest_photo)

    @latest_photo = PrinterLatestPhoto.for(printer, current_job)
  end

  # The newest photo is too old to show: the camera has stopped answering.
  def camera_offline?
    latest_photo.present? && latest_photo.stale?
  end

  def camera_refresh_token
    latest_photo&.captured_at&.to_i || printer.updated_at.to_i
  end

  def locals
    {
      printer: printer,
      presenter: self
    }
  end
end
