module EventsHelper
  EVENT_FILTER_LABELS = {
    'start' => 'Start',
    'end' => 'End',
    'attention' => 'Attention',
    'filament_change' => 'Filament change'
  }.freeze

  # Row accent for events the app caused itself (claim / filament enforcement).
  JOB_EVENT_TONES = {
    'claim_hold' => 'warning',
    'filament_hold' => 'danger',
    'claim_and_filament_hold' => 'danger',
    'claim_continued' => 'success',
    'claim_continue_failed' => 'danger',
    'filament_continued' => 'warning',
    'claim_cancelled' => 'danger'
  }.freeze

  def job_event_tone_class(job_event)
    tone = JOB_EVENT_TONES[job_event.reason]
    tone ? "job-event--#{tone}" : ''
  end

  def events_filter_href(filter_name)
    active = Array(params[:filter]).map(&:to_s).first
    events_path(filter: active == filter_name ? nil : filter_name)
  end

  def events_filter_chip_class(filter_name)
    classes = ['filter-chip']
    classes << 'active' if Array(params[:filter]).map(&:to_s).include?(filter_name)
    classes.join(' ')
  end

  def event_filter_label(filter_name)
    EVENT_FILTER_LABELS.fetch(filter_name, filter_name.humanize)
  end

  def event_row_printer(event)
    case event.record
    when JobEvent then event.record.job.printer
    when PrinterEvent then event.record.printer
    end
  end

  def event_row_label(event)
    case event.record
    when JobEvent
      event.record.headline
    when PrinterEvent
      'Filament change'
    end
  end

  def event_row_detail(event)
    case event.record
    when JobEvent
      parts = []
      if event.record.from_status.present?
        parts << "#{event.record.from_status} → #{event.record.to_status}"
      elsif event.record.to_status.present?
        parts << event.record.to_status
      end
      parts << event.record.message if event.record.message.present?
      parts.join(' · ')
    when PrinterEvent
      event.record.message
    end
  end

  def event_row_job(event)
    event.record.job if event.record.is_a?(JobEvent)
  end

  def event_status_dot_class(event)
    return 'status-muted' unless event.record.is_a?(JobEvent)

    tone = JOB_EVENT_TONES[event.record.reason]
    return "status-#{tone}" if tone

    case event.record.event_type
    when 'started' then 'status-success'
    when 'attention', 'error', 'paused' then 'status-warning'
    else 'status-muted'
    end
  end
end
