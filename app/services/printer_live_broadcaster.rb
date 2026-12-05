class PrinterLiveBroadcaster
  DASHBOARD_STREAM = :dashboard
  KIOSK_STREAM = :kiosk

  def self.broadcast(printer)
    AppUrl.with_url_options do
      broadcast_with_urls(printer)
    end
  end

  def self.broadcast_with_urls(printer)
    printer = printer.reload
    presenter = PrinterShowPresenter.new(printer)

    Turbo::StreamsChannel.broadcast_replace_to(
      printer,
      target: ActionView::RecordIdentifier.dom_id(printer, :live),
      partial: 'printers/live_panel',
      locals: presenter.locals
    )

    Turbo::StreamsChannel.broadcast_replace_to(
      printer,
      target: ActionView::RecordIdentifier.dom_id(printer, :prusalink_status),
      partial: 'printers/prusalink_status_dot',
      locals: { printer: printer }
    )

    # The dashboard differs per viewer, so it gets a refresh signal rather than rendered HTML.
    Turbo::StreamsChannel.broadcast_refresh_to(DASHBOARD_STREAM)

    broadcast_kiosk_tile(printer)
  end

  # The kiosk renders the same for everyone, so it gets the tile's HTML directly; a
  # refresh would make every wall display re-fetch the whole board each poll.
  def self.broadcast_kiosk_tile(printer)
    Turbo::StreamsChannel.broadcast_replace_to(
      KIOSK_STREAM,
      target: ActionView::RecordIdentifier.dom_id(printer, :kiosk),
      partial: 'kiosk/tile',
      locals: { tile: KioskPresenter.for_printer(printer) }
    )
  end

  private_class_method :broadcast_with_urls, :broadcast_kiosk_tile
end
