module JobTimelineFormatting
  private

  def initial_status(first_event)
    first_event.from_status.presence || status_for_event(first_event)
  end

  def status_for_event(event)
    JobTimelineCatalog::HOLD_STATUS_FOR_REASON[event.reason] || event.to_status.presence || inferred_status_for(event)
  end

  # A hold lasts until the print runs again or ends: a Bambu pause that then reads as
  # attention is still the same hold.
  def held_status(previous, status)
    still_held = JobTimelineCatalog::HOLD_STATUSES.include?(previous) && Job::CLAIM_WAIT_STATUSES.include?(status)
    still_held ? previous : status
  end

  # The bar's last stretch follows the job's live status, unless the app is still holding it.
  def tail_status(last_status)
    held_status(last_status, @job.status)
  end

  def inferred_status_for(event)
    case event.event_type
    when 'started', 'resumed' then 'printing'
    when 'attention' then 'attention'
    when 'error' then 'error'
    when 'paused' then 'paused'
    when 'finished' then 'finished'
    when 'cancelled' then 'cancelled'
    else @job.status
    end
  end

  def segment_title(status, seconds)
    "#{JobTimelineCatalog::STATUS_LABELS.fetch(status, status.humanize)} · #{duration_label(seconds)}"
  end

  def duration_label(seconds)
    total = seconds.to_i
    hours, remainder = total.divmod(3600)
    minutes, secs = remainder.divmod(60)

    if hours.positive?
      minutes.positive? ? "#{hours}h #{minutes}m" : "#{hours}h"
    elsif minutes.positive?
      "#{minutes}m"
    else
      "#{secs}s"
    end
  end

  def marker_title(event)
    parts = [event.headline]
    if event.from_status.present? && event.to_status.present?
      parts << "#{event.from_status} → #{event.to_status}"
    elsif event.to_status.present?
      parts << event.to_status
    end
    parts << event.message if event.message.present?
    parts.join(' · ')
  end
end
