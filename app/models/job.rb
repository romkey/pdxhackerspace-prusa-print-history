class Job < ApplicationRecord
  # How long after ClaimHoldCancellation stops a print the poller ignores the printer
  # still reporting it (see #claim_cancel_settling?).
  CLAIM_CANCEL_SETTLE_TIME = 5.minutes

  STATUSES = %w[pending printing paused attention error finished cancelled].freeze
  ACTIVE_STATUSES   = %w[printing paused attention error].freeze
  TERMINAL_STATUSES = %w[finished cancelled].freeze
  CLAIM_WAIT_STATUSES = %w[paused attention].freeze
  CLEAR_OUTCOMES = %w[success failed].freeze
  CLEAR_FAILURE_REASONS = {
    'spaghetti' => 'Spaghetti',
    'printer_jammed' => 'Printer jammed',
    'filament_issue' => 'Filament issue',
    'blobbed' => 'Blobbed',
    'other' => 'Other'
  }.freeze

  belongs_to :printer
  belongs_to :owner, class_name: 'User', optional: true
  belongs_to :cleared_by, class_name: 'User', optional: true

  has_many :tools,              -> { order(:tool_index) },  dependent: :destroy, inverse_of: :job
  has_many :telemetry_readings, -> { order(:recorded_at) }, dependent: :destroy, inverse_of: :job
  has_many :events, -> { order(:occurred_at) }, class_name: 'JobEvent', dependent: :destroy, inverse_of: :job
  has_many :photo_captures, dependent: :destroy

  has_one_attached :preview_image

  validates :filename, presence: true
  validates :status, presence: true, inclusion: { in: STATUSES }
  validates :prusalink_job_id, uniqueness: { scope: :printer_id, allow_nil: true }

  scope :active,    -> { where(status: ACTIVE_STATUSES) }
  scope :terminal,  -> { where(status: TERMINAL_STATUSES) }
  scope :recent,    -> { reorder(started_at: :desc, created_at: :desc) }
  scope :owned_by,  ->(user) { where(owner_id: user&.id) }

  after_commit :sync_owner_print_time_totals, on: %i[create update]
  after_update_commit :release_claim_hold, if: :claimed_while_held?
  after_commit :check_stuck_filament_detection, on: %i[create update], if: :just_ended?

  # Filename, owner, progress, preview, and photos of a private print are visible only to
  # its owner and to admins. Everything else about the print stays public.
  def details_visible_to?(user)
    return true unless private?
    return false if user.nil?

    user.admin? || owner_id == user.id
  end

  def active?
    ACTIVE_STATUSES.include?(status)
  end

  def terminal?
    TERMINAL_STATUSES.include?(status)
  end

  def label_printable?
    clearable?
  end

  def label_reprintable?
    cleared? && clear_outcome == 'success'
  end

  def clearable?
    (active? || status == 'finished') && cleared_at.nil?
  end

  def cleared?
    cleared_at.present?
  end

  def duration_seconds
    return total_duration_seconds if total_duration_seconds.present?
    return nil if started_at.nil?

    ((ended_at || Time.current) - started_at).to_i
  end

  def claim_held?
    claim_hold_at.present?
  end

  def filament_held?
    filament_hold_at.present?
  end

  # Claimed while held, and the printer not yet seen printing again: the poller keeps asking
  # it to continue (ClaimEnforcement).
  def claim_continue_pending?
    claim_continue_at.present?
  end

  # Paused by PrintStartHolds and not resumed since.
  def held?
    claim_held? || filament_held?
  end

  # Stopped (paused, or a Bambu pause that reads as attention) and unclaimed, where a claim
  # is what it's waiting for.
  def awaiting_claim?
    owner_id.nil? && paused_for_claim?
  end

  # Stopped because of claim enforcement: the app paused it for a claim (claim_hold_at,
  # claim_pause_count), or it is stopped on a printer that enforces claims, which would only
  # pause it again if it were continued unclaimed. The hold flags alone aren't relied on, so
  # a missing one can't keep a claim from continuing the print.
  def paused_for_claim?
    return false unless CLAIM_WAIT_STATUSES.include?(status)

    claim_held? || claim_pause_count.positive? || printer.enforces_claims?
  end

  # Cancelled by ClaimHoldCancellation recently enough that the printer may still be reporting
  # the print as running: the poller keeps it cancelled rather than reviving it.
  def claim_cancel_settling?
    claim_cancelled_at.present? && claim_cancelled_at > CLAIM_CANCEL_SETTLE_TIME.ago
  end

  # Paused for a claim as many times as Setting.claim_hold_max_pauses allows: continuing it
  # again without a claim cancels it.
  def claim_pauses_used_up?
    claim_pause_count >= Setting.claim_hold_max_pauses
  end

  private

  # Also on any active print on a claim-enforcing printer: a poll may be pausing it right now
  # with an in-memory copy that predates the claim. ClaimEnforcement re-reads the job and does
  # nothing if it isn't held.
  def claimed_while_held?
    return false unless saved_change_to_owner_id? && owner_id.present?

    claim_held? || paused_for_claim? || (active? && printer.enforces_claims?)
  end

  def release_claim_hold
    ClaimHoldReleaseJob.perform_later(id)
  end

  def just_ended?
    saved_change_to_status? && terminal?
  end

  # A print's G-code can turn detection off and leave it off. The wait lets the printer
  # finish parking.
  def check_stuck_filament_detection
    return unless StuckFilamentCheck.checkable?(printer)

    StuckFilamentCheckJob.set(wait: 30.seconds).perform_later(printer_id)
  end

  def sync_owner_print_time_totals
    return unless print_time_totals_dirty?

    PrintTimeAccounting.sync_users_for_job!(self, previous_owner_id: owner_id_before_last_save)
  end

  def print_time_totals_dirty?
    saved_change_to_status? ||
      saved_change_to_total_duration_seconds? ||
      saved_change_to_started_at? ||
      saved_change_to_ended_at? ||
      saved_change_to_owner_id?
  end
end
