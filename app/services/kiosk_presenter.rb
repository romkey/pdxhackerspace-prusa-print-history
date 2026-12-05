# View data for /kiosk, the wall display read from across the room. Every tile is rendered
# the same way for every viewer (and for the anonymous Turbo Stream broadcast), so private
# prints never show their filename here, whoever is looking.
class KioskPresenter
  # state => label. The state is also the tile's CSS modifier, which picks its color.
  STATE_LABELS = {
    'available' => 'Available',
    'busy' => 'Printing',
    'paused' => 'Paused',
    'attention' => 'Needs attention',
    'error' => 'Error',
    'offline' => 'Offline',
    'out-of-service' => 'Out of service'
  }.freeze
  STATE_FOR_STATUS = { 'printing' => 'busy', 'paused' => 'paused', 'attention' => 'attention',
                       'error' => 'error' }.freeze

  Tile = Struct.new(:printer, :job, keyword_init: true) do
    def state
      return 'out-of-service' if printer.out_of_service?
      return 'offline' if printer.prusalink_connection_status == :unreachable

      KioskPresenter::STATE_FOR_STATUS.fetch(printer.display_status, 'available')
    end

    def state_label
      return 'Waiting for a claim' if job&.awaiting_claim?

      KioskPresenter::STATE_LABELS.fetch(state)
    end

    # Out-of-service and offline printers may still have a stale active job row; only a
    # reachable printer's job is worth a countdown.
    def active?
      job.present? && %w[out-of-service offline].exclude?(state)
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
      return nil unless active? && job.details_visible_to?(nil)

      File.basename(job.filename.to_s, '.*').presence
    end

    def filament_label
      materials = active? ? job.tools.map(&:material).compact_blank : []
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
    @tiles ||= @printers.map { |printer| Tile.new(printer: printer, job: active_jobs[printer.id]) }
  end

  # Two columns; the rows split the screen height evenly so the whole fleet fits without
  # scrolling.
  def rows
    [(tiles.size / 2.0).ceil, 1].max
  end

  private

  def active_jobs
    @active_jobs ||= Job.active
                        .where(printer_id: @printers.map(&:id))
                        .includes(:tools)
                        .order(:started_at)
                        .index_by(&:printer_id)
  end
end
