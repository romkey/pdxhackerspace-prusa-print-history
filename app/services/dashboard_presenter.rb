class DashboardPresenter
  ATTENTION_OUTLINE_STATUSES = %w[paused attention error].freeze
  OUTLINE_FOR_STATUS = { 'printing' => 'printing', 'idle' => 'ready' }.freeze
  EXCLUSIVE_STATUS_FILTERS = %w[idle printing attention offline].freeze
  STATUS_FILTERS = EXCLUSIVE_STATUS_FILTERS
  SPECIAL_FILTERS = (STATUS_FILTERS + %w[my_prints]).freeze

  Card = Struct.new(:printer, :current_job, :last_job, :heads, :snapshot, :camera_offline, :latest_reading,
                    keyword_init: true) do
    def idle?
      current_job.nil?
    end

    def printing?
      current_job&.active?
    end

    def preview_job
      current_job || last_job
    end

    def preview_attached?
      preview_job&.preview_image&.attached?
    end

    # Only a recent photo is shown: an old one would pass off a stale bed as the live view.
    def snapshot_attached?
      snapshot&.image&.attached? && !camera_offline?
    end

    def camera_offline? = camera_offline == true

    def primary_head
      heads.first
    end

    def material_label
      primary_head&.material.presence || '---'
    end

    def nozzle_label
      return '---' unless primary_head

      "#{primary_head.nozzle_size_mm.to_f.round(1)}mm"
    end

    def bed_temp_c
      latest_reading&.bed_temp
    end

    def nozzle_temp_c
      latest_reading&.tool_temp(0)
    end

    def enclosure_temp_c
      latest_reading&.enclosure_temp || printer.enclosure_temp
    end

    def ambient_temp_c
      latest_reading&.ambient_temp || printer.ambient_temp
    end

    def image_outline_status
      return 'out-of-service' if printer.out_of_service?
      return 'claim' if current_job&.awaiting_claim?

      status = printer.display_status
      return DashboardPresenter::OUTLINE_FOR_STATUS[status] if DashboardPresenter::OUTLINE_FOR_STATUS.key?(status)
      return 'ready' if printer.prusalink_connection_status == :reachable &&
                        DashboardPresenter::ATTENTION_OUTLINE_STATUSES.exclude?(status)

      'attention'
    end
  end

  attr_reader :recent_events, :active_filters

  def initialize(printers:, active_jobs_by_printer:, last_jobs_by_printer:, recent_events:, **options)
    @printers = printers
    @active_jobs_by_printer = active_jobs_by_printer
    @last_jobs_by_printer = last_jobs_by_printer
    @recent_events = recent_events
    @current_user = options[:current_user]
    @active_filters = normalize_filters(options.fetch(:filters, []))
  end

  def cards
    @cards ||= @printers.map { |printer| build_card(printer) }
  end

  def filtered_cards
    return cards if active_filters.empty?

    cards.select { |card| matches_filters?(card) }
  end

  def material_filters
    @material_filters ||= cards.flat_map { |card| card.heads.map(&:material) }.compact_blank.uniq.sort
  end

  def printer_count
    @printers.size
  end

  def active_job_count
    @active_jobs_by_printer.size
  end

  private

  def normalize_filters(raw_filters)
    selected = Array(raw_filters).map(&:to_s).compact_blank
    selected -= ['my_prints'] unless @current_user
    selected -= ['available']
    exclusive = selected & EXCLUSIVE_STATUS_FILTERS
    selected = selected - EXCLUSIVE_STATUS_FILTERS + [exclusive.last] if exclusive.size > 1
    allowed = SPECIAL_FILTERS + material_filters
    selected.select { |filter| allowed.include?(filter) }
  end

  def matches_filters?(card)
    active_filters.all? { |filter| matches_filter?(card, filter) }
  end

  def matches_filter?(card, filter)
    case filter
    when 'attention' then card_attention?(card)
    when 'idle' then card_idle?(card)
    when 'printing' then card_printing?(card)
    when 'offline' then card_offline?(card)
    when 'my_prints' then card_my_print?(card)
    else card_material?(card, filter)
    end
  end

  def card_attention?(card)
    return false if card.printer.out_of_service?

    card.printer.prusalink_connection_status == :reachable &&
      ATTENTION_OUTLINE_STATUSES.include?(card.printer.display_status)
  end

  def card_idle?(card)
    return false if card.printer.out_of_service?

    card.printer.prusalink_connection_status == :reachable &&
      card.printer.display_status == 'idle'
  end

  def card_printing?(card)
    return false if card.printer.out_of_service?

    card.printer.prusalink_connection_status == :reachable &&
      card.printer.display_status == 'printing'
  end

  def card_offline?(card)
    card.printer.prusalink_connection_status != :reachable
  end

  def card_my_print?(card)
    return false unless @current_user

    job = card.current_job || card.last_job
    job&.owner_id == @current_user.id
  end

  def card_material?(card, material)
    card.heads.any? { |head| head.material == material }
  end

  def build_card(printer)
    job = @active_jobs_by_printer[printer.id]
    snapshot = PrinterLatestPhoto.for(printer, job)
    Card.new(
      printer: printer,
      current_job: job,
      last_job: job ? nil : @last_jobs_by_printer[printer.id],
      heads: printer.printer_heads.sort_by(&:tool_index),
      snapshot: snapshot,
      camera_offline: snapshot.present? && snapshot.stale?(cutoff: camera_cutoff),
      latest_reading: latest_reading(job)
    )
  end

  def latest_reading(job)
    return nil unless job

    job.telemetry_readings.order(:recorded_at).last
  end

  def camera_cutoff = (@camera_cutoff ||= PhotoCapture.stale_cutoff)
end
