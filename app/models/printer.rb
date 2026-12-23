class Printer < ApplicationRecord
  include PrinterLan
  include PrinterSyslogSender

  encrypts :prusalink_key
  encrypts :prusa_connect_token

  before_save :ensure_prusa_connect_fingerprint

  HA_ENCLOSURE_TEMP_SUFFIX = '_bme680_temperature'.freeze
  HA_HUMIDITY_SUFFIX       = '_bme680_humidity'.freeze
  OPERATIONAL_STATES  = %w[unknown idle printing paused attention error finished cancelled].freeze
  ENVIRONMENT_COLUMNS = %w[
    operational_state ambient_temp enclosure_temp enclosure_humidity environment_updated_at
  ].freeze
  CONNECTIVITY_COLUMNS = %w[prusalink_reachable prusalink_checked_at].freeze

  has_many :jobs, dependent: :destroy
  has_many :service_entries, dependent: :destroy, inverse_of: :printer
  has_many :photo_captures, dependent: :destroy
  belongs_to :camera_issue, class_name: 'ServiceEntry', optional: true
  has_many :printer_events, -> { order(:occurred_at) }, dependent: :destroy, inverse_of: :printer
  has_many :printer_heads, -> { order(:tool_index) }, dependent: :destroy, inverse_of: :printer
  has_many :filament_rules, class_name: 'PrinterFilamentRule', dependent: :delete_all, inverse_of: :printer

  validates :name,     presence: true, uniqueness: { case_sensitive: false }
  validates :hostname, presence: true
  validates :operational_state, inclusion: { in: OPERATIONAL_STATES }, if: :environment_tracking?

  normalizes :required_training, with: ->(value) { TrainingTopics.normalize(value) }

  scope :ordered, -> { order(:name) }

  # Claim enforcement applies to this printer: the global setting is on and the printer
  # hasn't been opted out.
  def enforces_claims?
    Setting.enforce_claims? && enforce_claims?
  end

  # Filament enforcement applies to this printer, as with enforces_claims?.
  def enforces_filament_types?
    Setting.enforce_filament_types? && enforce_filament_types?
  end

  # The admin's override for a filament type on this printer, or nil when the automatic
  # answer applies. Reads the loaded rules, so checking every type costs one query.
  def filament_rule_for(filament_type)
    filament_rules.detect { |rule| rule.filament_type_id == filament_type.id }
  end

  # 'auto', 'allow' or 'ban' for each filament type, the way the override form submits them.
  # Replaces every rule at once.
  def apply_filament_rules!(modes)
    transaction do
      filament_rules.delete_all
      modes.to_h.each do |type_id, mode|
        next unless %w[allow ban].include?(mode.to_s)

        filament_rules.create!(filament_type_id: type_id, allowed: mode.to_s == 'allow')
      end
    end
    filament_rules.reset
  end

  def self.environment_tracking?
    column_names.include?('operational_state')
  end

  delegate :environment_tracking?, to: :class

  def self.connection_tracking?
    column_names.include?('prusalink_reachable')
  end

  delegate :connection_tracking?, to: :class

  def enclosure_temp_sensor
    return nil if ha_base_sensor.blank?

    "#{ha_base_sensor}#{HA_ENCLOSURE_TEMP_SUFFIX}"
  end

  def humidity_sensor
    return nil if ha_base_sensor.blank?

    "#{ha_base_sensor}#{HA_HUMIDITY_SUFFIX}"
  end

  def camera?
    camera_url.present?
  end

  def camera_configured?
    camera? || connection_configured?
  end

  # A printer we already know is down, and that has no camera URL of its own,
  # has nothing to photograph. Hitting it every minute only fills the log.
  def capture_photos?
    return false unless camera? || connection_configured?
    return false if prusalink_reachable == false && !camera?

    true
  end

  def prusalink?
    hostname.present? && prusalink_key.present?
  end

  def prusa_connect?
    prusa_connect_token.present? && prusa_connect_fingerprint.present?
  end

  def prusa_connect_api?
    prusa_connect_uuid.present? && PrusaConnectCredential.current&.configured? == true
  end

  def home_assistant?
    ha_base_sensor.present?
  end

  def current_job
    jobs.where(status: %w[printing paused attention error]).order(started_at: :desc).first
  end

  # The job whose photos the printer's camera is currently showing: the active one, or
  # whatever was printed most recently and may still be sitting on the bed.
  def latest_job
    current_job || jobs.recent.first
  end

  def display_status
    job_status = current_job&.status
    if environment_tracking? && operational_state.present? && operational_state != 'unknown'
      return job_status if job_status.present?

      return operational_state
    end

    job_status || 'idle'
  end

  def idle?
    display_status == 'idle'
  end

  def out_of_service?
    out_of_service_since.present?
  end

  def prusalink_connection_status
    return :unconfigured unless connection_configured?

    return :unknown unless connection_tracking? && !prusalink_reachable.nil?

    prusalink_reachable ? :reachable : :unreachable
  end

  private

  def ensure_prusa_connect_fingerprint
    return if prusa_connect_token.blank?

    self.prusa_connect_fingerprint ||= PrusaConnect::Fingerprint.generate
  end
end
