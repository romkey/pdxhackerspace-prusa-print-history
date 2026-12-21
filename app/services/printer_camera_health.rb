# Follows whether a printer's camera is answering. PrinterPhotoCapture reports each attempt:
# once snapshots have failed for Setting.camera_stale_minutes, the printer gets an automatic
# problem in its service log; the next good snapshot resolves it.
#
# Printers that have never produced a photo and have no camera URL of their own are left
# alone: plenty of PrusaLink printers simply have no camera.
class PrinterCameraHealth
  SUMMARY = 'Camera not responding'.freeze

  def self.record_success!(printer, at: Time.current) = new(printer).record_success!(at:)
  def self.record_failure!(printer, at: Time.current) = new(printer).record_failure!(at:)

  def initialize(printer)
    @printer = printer
  end

  def record_success!(at: Time.current)
    return if @printer.camera_failing_since.nil? && @printer.camera_issue_id.nil?

    ServiceEntry.transaction do
      issue = @printer.camera_issue
      PrinterServiceLog.resolve_automatic_problem!(issue, at:) if issue&.open_problem?
      @printer.update!(camera_failing_since: nil, camera_issue: nil)
    end
  end

  def record_failure!(at: Time.current)
    return unless camera_expected?

    @printer.update!(camera_failing_since: at) if @printer.camera_failing_since.nil?
    return if @printer.camera_issue_id.present?
    return if @printer.camera_failing_since > at - Setting.camera_stale_minutes.minutes

    open_issue!(at)
  end

  private

  def camera_expected?
    @printer.camera? || @printer.photo_captures.exists?
  end

  def open_issue!(at)
    ServiceEntry.transaction do
      issue = PrinterServiceLog.report_automatic_problem!(printer: @printer, summary: SUMMARY, details:,
                                                          occurred_at: at)
      @printer.update!(camera_issue: issue)
    end
    Rails.logger.info("Photo capture #{@printer.name}: camera offline, opened service log problem")
  end

  def details
    since = I18n.l(@printer.camera_failing_since, format: :precise)
    "No snapshot from the camera since #{since}. Logged automatically; it is resolved automatically " \
      'when the camera answers again.'
  end
end
