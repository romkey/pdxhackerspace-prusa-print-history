class JobEvent < ApplicationRecord
  EVENT_TYPES = %w[
    started
    status_changed
    attention
    error
    paused
    resumed
    finished
    cancelled
  ].freeze

  # Why the app itself paused, continued or cancelled a print (claim and filament
  # enforcement). Events the printer reported on its own have no reason.
  HEADLINES = {
    'claim_hold' => 'Paused: waiting for a claim',
    'filament_hold' => 'Paused: filament not allowed on this printer',
    'claim_and_filament_hold' => 'Paused: filament not allowed on this printer, and waiting for a claim',
    'claim_continued' => 'Claimed: print continued',
    'claim_continue_failed' => "Claimed, but the printer didn't continue",
    'filament_continued' => 'Continued at the printer despite the filament hold',
    'claim_cancelled' => 'Cancelled: nobody claimed it'
  }.freeze
  REASONS = HEADLINES.keys.freeze
  HOLD_REASONS = %w[claim_hold filament_hold claim_and_filament_hold].freeze

  belongs_to :job
  has_one_attached :photo

  validates :event_type, presence: true, inclusion: { in: EVENT_TYPES }
  validates :reason, inclusion: { in: REASONS }, allow_nil: true
  validates :occurred_at, presence: true

  scope :ordered, -> { reorder(:occurred_at) }
  scope :recent,  -> { reorder(occurred_at: :desc) }

  def headline
    HEADLINES.fetch(reason) { event_type.humanize }
  end

  def enforcement?
    reason.present?
  end
end
