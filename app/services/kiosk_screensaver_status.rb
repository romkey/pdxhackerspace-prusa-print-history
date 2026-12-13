# Whether the kiosk screensaver would run right now, and if not, why: for the status line on
# Settings -> Kiosk, so an admin can see what is holding it up without a browser console. The
# kiosk itself decides in kiosk_controller.js from the same tile data; it also waits for the
# board to be current, the clear dialog to be closed and nobody to have touched the screen.
class KioskScreensaverStatus
  Blocker = Struct.new(:printer_name, :reason, keyword_init: true)

  def initialize(presenter: KioskPresenter.new)
    @presenter = presenter
  end

  # Like the kiosk, which needs at least one tile, all of them idle.
  def ready?
    enabled_images.positive? && !no_printers? && blockers.empty?
  end

  def enabled_images
    @enabled_images ||= KioskScreensaverImage.enabled.count
  end

  def total_images
    @total_images ||= KioskScreensaverImage.count
  end

  def no_printers?
    @presenter.tiles.empty?
  end

  # The printers keeping the board up, each with what it is doing.
  def blockers
    @blockers ||= @presenter.tiles.reject(&:idle?).map do |tile|
      Blocker.new(printer_name: tile.printer.name, reason: reason_for(tile))
    end
  end

  private

  def reason_for(tile)
    label = tile.state_label.downcase
    return label unless tile.clearable?
    return 'print on the bed waiting to be cleared' if tile.state == 'available'

    "#{label}, waiting to be cleared"
  end
end
