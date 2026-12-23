# App-wide settings, one area per page (SettingsSections). Each page's form posts back to its
# own section, and only the fields it submits are saved.
class SettingsController < ApplicationController
  layout 'settings'

  before_action :require_admin

  SETTING_FIELDS = %i[
    default_ambient_sensor dashboard_heading footer_text footer_link_label footer_link_url
    camera_stale_minutes image_retention_months delete_job_history job_history_retention_months
    syslog_retention_days
    prusa_untrained_message prusa_trained_account_message
    enforce_claims enforce_claims_webhook_url claim_hold_max_pauses enforce_filament_types training_topics
    kiosk_clear_location clear_instructions kiosk_tile_styles
    screensaver_delay_minutes screensaver_duration_minutes screensaver_gap_minutes
  ].concat(ApiSettings::KEYS.map(&:to_sym)).freeze

  def show
    @section = section_param
    return redirect_to(settings_section_path(SettingsSections::DEFAULT)) unless @section

    load_section
    render @section
  end

  def update
    settings = params[:settings] || {}

    SETTING_FIELDS.each do |field|
      next unless settings.key?(field)

      Setting.public_send("#{field}=", settings[field])
    end
    redirect_to return_path, notice: 'Settings saved.'
  end

  private

  # The :section path segment, when it names a section.
  def section_param
    request.path_parameters[:section].presence_in(SettingsSections::ALL)
  end

  def load_section
    case @section
    when 'printers' then @printers = Printer.ordered.includes(:filament_rules)
    when 'prusa_connect' then @prusa_connect = PrusaConnectCredential.current
    when 'home_assistant' then @home_assistant = Setting.home_assistant_health
    when 'kiosk' then load_kiosk
    when 'training' then load_training
    end
  end

  def load_kiosk
    @screensaver_images = KioskScreensaverImage.ordered.with_attached_image
    @screensaver_status = KioskScreensaverStatus.new
    @tile_styles = KioskTileStyles.load
  end

  def load_training
    @printers = Printer.ordered
    @filament_types = FilamentType.ordered
  end

  # Back to the page the form was on: its section, or the filament types page for the
  # filament enforcement toggle there.
  def return_path
    return filament_types_path if params[:return_to] == 'filament_types'

    settings_section_path(section_param || SettingsSections::DEFAULT)
  end
end
