class StuckFilamentCheckJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(printer_id)
    StuckFilamentCheck.new(Printer.find(printer_id)).ask!
  rescue StuckFilamentCheck::NotPossible => e
    Rails.logger.info("[StuckFilamentCheck] skipped: #{e.message}")
  end
end
