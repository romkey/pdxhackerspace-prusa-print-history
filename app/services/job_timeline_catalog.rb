module JobTimelineCatalog
  STATUS_CLASSES = {
    'printing' => 'job-timeline__segment--printing',
    'paused' => 'job-timeline__segment--paused',
    'attention' => 'job-timeline__segment--attention',
    'error' => 'job-timeline__segment--error',
    'finished' => 'job-timeline__segment--finished',
    'cancelled' => 'job-timeline__segment--cancelled',
    'pending' => 'job-timeline__segment--pending',
    'claim_hold' => 'job-timeline__segment--claim-hold',
    'filament_hold' => 'job-timeline__segment--filament-hold'
  }.freeze

  STATUS_LABELS = {
    'printing' => 'Printing',
    'paused' => 'Paused',
    'attention' => 'Attention',
    'error' => 'Error',
    'finished' => 'Finished',
    'cancelled' => 'Cancelled',
    'pending' => 'Pending',
    'claim_hold' => 'Paused waiting for a claim',
    'filament_hold' => 'Paused: filament not allowed'
  }.freeze

  # Segment status while the app holds a print, by the hold event's reason.
  HOLD_STATUS_FOR_REASON = {
    'claim_hold' => 'claim_hold',
    'filament_hold' => 'filament_hold',
    'claim_and_filament_hold' => 'filament_hold'
  }.freeze
  HOLD_STATUSES = HOLD_STATUS_FOR_REASON.values.uniq.freeze

  MARKER_CLASSES = {
    'started' => 'job-timeline__mark--success',
    'resumed' => 'job-timeline__mark--success',
    'attention' => 'job-timeline__mark--danger',
    'error' => 'job-timeline__mark--danger',
    'paused' => 'job-timeline__mark--warning',
    'finished' => 'job-timeline__mark--muted',
    'cancelled' => 'job-timeline__mark--muted',
    'status_changed' => 'job-timeline__mark--muted',
    'claim_hold' => 'job-timeline__mark--warning',
    'filament_hold' => 'job-timeline__mark--danger',
    'claim_and_filament_hold' => 'job-timeline__mark--danger',
    'claim_continued' => 'job-timeline__mark--success',
    'claim_continue_failed' => 'job-timeline__mark--danger',
    'filament_continued' => 'job-timeline__mark--warning',
    'claim_cancelled' => 'job-timeline__mark--danger'
  }.freeze

  MARKER_SHORT_LABELS = {
    'started' => 'S',
    'resumed' => 'R',
    'attention' => 'A',
    'error' => 'E',
    'paused' => 'P',
    'finished' => 'F',
    'cancelled' => 'X',
    'status_changed' => 'C',
    'claim_hold' => 'W',
    'filament_hold' => 'M',
    'claim_and_filament_hold' => 'M',
    'claim_continued' => 'K',
    'claim_continue_failed' => 'N',
    'filament_continued' => 'G',
    'claim_cancelled' => 'U'
  }.freeze

  MARKER_LABELS = {
    'started' => 'Started',
    'resumed' => 'Resumed',
    'attention' => 'Attention',
    'error' => 'Error',
    'paused' => 'Paused',
    'finished' => 'Finished',
    'cancelled' => 'Cancelled',
    'status_changed' => 'Status change',
    'claim_hold' => 'Paused: waiting for a claim',
    'filament_hold' => 'Paused: filament not allowed',
    'claim_and_filament_hold' => 'Paused: filament not allowed',
    'claim_continued' => 'Claimed: print continued',
    'claim_continue_failed' => "Claimed, but the printer didn't continue",
    'filament_continued' => 'Continued despite the filament hold',
    'claim_cancelled' => 'Cancelled: nobody claimed it'
  }.freeze
end
