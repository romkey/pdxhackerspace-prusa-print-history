# Hourly. Printers that are busy skip their check when it runs (StuckFilamentCheck#ask!).
class FanOutStuckFilamentChecksJob < ApplicationJob
  queue_as :default

  def perform
    Printer.find_each do |printer|
      StuckFilamentCheckJob.perform_later(printer.id) if StuckFilamentCheck.checkable?(printer)
    end
  end
end
