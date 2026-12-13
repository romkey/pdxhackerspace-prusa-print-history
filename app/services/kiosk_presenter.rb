# View data for /kiosk, the wall display read from across the room. Every tile is rendered
# the same way for every viewer (and for the anonymous Turbo Stream broadcast), so private
# prints never show their filename here, whoever is looking.
class KioskPresenter
  # state => label. The state is also the tile's CSS modifier; its look is KioskTileStyles'.
  STATE_LABELS = {
    'available' => 'Available',
    'busy' => 'Printing',
    'paused' => 'Paused',
    'attention' => 'Needs attention',
    'error' => 'Error',
    'claim' => 'Waiting for a claim',
    'done' => 'Print done',
    'offline' => 'Offline',
    'out-of-service' => 'Out of service'
  }.freeze
  STATE_FOR_STATUS = { 'printing' => 'busy', 'paused' => 'paused', 'attention' => 'attention',
                       'error' => 'error' }.freeze
  # Nothing happening on these: when every tile is one of them the screensaver may run.
  IDLE_STATES = %w[available offline out-of-service].freeze
  # Nobody is using these printers, so a print left on the bed doesn't keep the board up.
  UNUSED_STATES = %w[offline out-of-service].freeze
  # A print someone at the kiosk can take off the bed: done, or stopped by an error. Running
  # and paused prints are left to the printer page.
  CLEARABLE_STATUSES = %w[finished error].freeze

  # Small print, not meant to be read from across the room.
  FEATURE_LABELS = { ventilation: 'Ventilated', hardened_nozzle: 'Hardened nozzle', high_flow: 'High flow' }.freeze

  Tile = Struct.new(:printer, :job, :outage_reason, :styles, keyword_init: true) do
    def state
      return 'out-of-service' if printer.out_of_service?
      return 'offline' if printer.prusalink_connection_status == :unreachable
      return 'claim' if job&.awaiting_claim?
      return 'done' if done?

      KioskPresenter::STATE_FOR_STATUS.fetch(printer.display_status, 'available')
    end

    # Which look (KioskTileStyles) the tile wears: its state, except that a finished print
    # nobody has claimed gets its own.
    def appearance
      unclaimed_done? ? 'done-unclaimed' : state
    end

    # Its colors and effect, as set on Settings -> Kiosk.
    def style
      (styles || KioskTileStyles.new)[appearance]
    end

    def state_label
      KioskPresenter::STATE_LABELS.fetch(state)
    end

    # An offline or out-of-service printer is idle whatever is on its bed (it can still be
    # cleared from its tile); an available one only once nothing is waiting to be cleared.
    def idle?
      return true if KioskPresenter::UNUSED_STATES.include?(state)

      KioskPresenter::IDLE_STATES.include?(state) && !clearable?
    end

    # The last print finished and is still on the bed.
    def done?
      job.present? && job.status == 'finished' && !job.cleared?
    end

    # Tapping the tile opens the clear dialog (KioskClearancesController).
    def clearable?
      job.present? && job.clearable? && KioskPresenter::CLEARABLE_STATUSES.include?(job.status)
    end

    # A running print nobody has claimed yet.
    def unclaimed?
      active? && job.owner_id.nil?
    end

    # A finished print still on the bed that nobody has claimed.
    def unclaimed_done?
      state == 'done' && job.owner_id.nil?
    end

    # Claims are enforced here, so an unclaimed print will be (or already is) paused until
    # someone claims it: the tile should be hard to miss.
    def claim_enforced?
      unclaimed? && printer.enforces_claims?
    end

    def claim_note
      return 'Unclaimed' if unclaimed_done?
      return nil unless unclaimed?
      return 'Claim it in the app to resume' if state == 'claim'
      return 'Unclaimed · claim it or it will pause' if claim_enforced?

      'Unclaimed'
    end

    def features
      keys = []
      keys << :ventilation if printer.ventilation?
      keys << :hardened_nozzle if printer.hardened_nozzle?
      keys << :high_flow if heads.any?(&:high_flow?)
      keys.map { |key| KioskPresenter::FEATURE_LABELS.fetch(key) }
    end

    # Out-of-service and offline printers may still have a stale active job row; only a
    # reachable printer's job is worth a countdown.
    def active?
      job.present? && job.active? && %w[out-of-service offline].exclude?(state)
    end

    # The tile describes a job: one running now, or one done and waiting to be cleared.
    def showing_job?
      active? || state == 'done'
    end

    def seconds_left
      return nil unless active? && job.estimated_finish_at

      [(job.estimated_finish_at - Time.current).round, 0].max
    end

    def progress_percent
      return nil unless active? && job.progress_percent

      job.progress_percent.to_f.clamp(0, 100).round
    end

    def filename
      return nil unless showing_job? && job.details_visible_to?(nil)

      File.basename(job.filename.to_s, '.*').presence
    end

    def filament_label
      materials = showing_job? ? job.tools.map(&:material).compact_blank : []
      materials = heads.map(&:material).compact_blank if materials.empty?
      materials.uniq.join(' · ').presence
    end

    def nozzle_label
      sizes = heads.map { |head| head.nozzle_size_mm.to_f.round(2) }.uniq
      return nil if sizes.empty?

      "#{sizes.map { |size| format('%g', size) }.join(' · ')} mm"
    end

    def heads
      printer.printer_heads.sort_by(&:tool_index)
    end
  end

  def self.for_printer(printer)
    new(printers: Printer.where(id: printer.id)).tiles.first
  end

  def initialize(printers: Printer.ordered)
    @printers = printers.includes(:printer_heads).to_a
  end

  def tiles
    @tiles ||= @printers.map do |printer|
      Tile.new(printer: printer, job: jobs[printer.id], outage_reason: outage_reasons[printer.id], styles: styles)
    end
  end

  # Two columns; the rows split the screen height evenly so the whole fleet fits without
  # scrolling.
  def rows
    [(tiles.size / 2.0).ceil, 1].max
  end

  private

  def styles
    @styles ||= KioskTileStyles.load
  end

  # The reason given when each out-of-service printer was taken out of service.
  def outage_reasons
    @outage_reasons ||= @printers.select(&:out_of_service?).to_h do |printer|
      entry = printer.service_entries.where(kind: 'out_of_service').recent.first
      [printer.id, entry&.summary]
    end
  end

  # The print running on each printer, or else its last print if that is still on the bed.
  def jobs
    @jobs ||= ActionableJobs.by_printer(@printers).tap do |by_printer|
      ActiveRecord::Associations::Preloader.new(records: by_printer.values.compact, associations: :tools).call
    end
  end
end
