module ApplicationHelper
  include Chartkick::Helper

  FLASH_CLASSES = {
    'notice' => 'success',
    'success' => 'success',
    'alert' => 'warning',
    'warning' => 'warning',
    'error' => 'danger',
    'danger' => 'danger',
    'info' => 'info'
  }.freeze

  def bootstrap_class_for(flash_type)
    FLASH_CLASSES.fetch(flash_type.to_s, 'info')
  end

  # View-side adapter for Job#details_visible_to?.
  def job_details_visible?(job)
    job.nil? || job.details_visible_to?(job_visibility_viewer)
  end

  # A camera photo shows whatever is on the bed: `job` is the printer's current or last print,
  # and the photo may still be of the print before it.
  def camera_photo_visible?(photo, job)
    job_details_visible?(job) && job_details_visible?(photo&.job)
  end

  # Turbo Stream broadcasts (PrinterLiveBroadcaster) render with no request and therefore no
  # viewer. That channel is shared by every subscriber, so a private print must be redacted
  # for all of them -- the owner still sees the full panel on load, just not in live updates.
  def job_visibility_viewer
    return nil unless respond_to?(:current_user)

    current_user
  end

  def app_version
    @app_version ||= Rails.root.join('VERSION').read.strip
  rescue Errno::ENOENT
    'unknown'
  end

  def job_eta_label(job)
    return nil unless job&.estimated_finish_at

    if job.estimated_finish_at <= Time.current
      'finishing soon'
    else
      "Done in #{distance_of_time_in_words(Time.current, job.estimated_finish_at)}"
    end
  end

  GITHUB_REPO_URL = 'https://github.com/romkey/pdxhackerspace-prusa-print-history'.freeze
  APP_NAME = '3D Printer History'.freeze
  PDX_HACKERSPACE_URL = 'https://pdxhackerspace.org'.freeze

  def github_repo_url
    GITHUB_REPO_URL
  end

  def app_name
    APP_NAME
  end

  def pdx_hackerspace_url
    PDX_HACKERSPACE_URL
  end

  def storage_blob_path(attachment)
    rails_blob_path(attachment, only_path: true)
  end

  def dashboard_heading
    Setting.dashboard_heading.presence || 'PDX Hackerspace'
  end

  def footer_text
    Setting.footer_text.presence || "#{APP_NAME} v#{app_version}"
  end

  def status_export_visible?
    logged_in? || internal_network?
  end

  def printer_status_dot_class(printer)
    return 'status-warning' if printer.out_of_service?
    return 'status-success' if printer.prusalink_connection_status == :reachable

    'status-danger'
  end

  def printer_status_label(printer)
    return 'out of service' if printer.out_of_service?
    return 'offline' unless printer.prusalink_connection_status == :reachable
    return "#{printer.display_status} · waiting for a claim" if printer.current_job&.awaiting_claim?

    printer.display_status
  end

  def printer_idle_dot_class(printer)
    printer_status_dot_class(printer)
  end

  def dashboard_temp_label(value)
    return 'n/a' if value.blank?

    value.to_f.round(0).to_s
  end

  def format_print_duration(seconds)
    seconds = seconds.to_i
    return '—' if seconds <= 0

    hours, remainder = seconds.divmod(3600)
    minutes, = remainder.divmod(60)

    if hours.positive?
      minutes.positive? ? "#{hours}h #{minutes}m" : "#{hours}h"
    else
      "#{minutes}m"
    end
  end

  def format_print_duration_cell(seconds)
    if seconds.to_i <= 0
      tag.span('—', class: 'text-secondary')
    else
      format_print_duration(seconds)
    end
  end
end
