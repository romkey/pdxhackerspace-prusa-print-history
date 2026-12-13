# The kiosk's clear dialog: tap a tile whose print is done and say how it went. "Clear to
# <location>" clears it as a success and prints a receipt; the failure buttons clear it as
# failed. The dialog loads into the kiosk's #kiosk_dialog Turbo Frame.
class KioskClearancesController < ApplicationController
  layout false

  before_action :require_login_or_internal
  before_action :set_job
  before_action :require_kiosk_clearable

  def new
    render :new, locals: dialog_locals
  end

  def create
    result = JobClearPrintService.call(job: @job, cleared_by: current_user, outcome: outcome,
                                       failure_reason: failure_reason, print_label: print_receipt?,
                                       label_printer: LabelPrinter.default)
    printer = @job.printer
    PrinterLiveBroadcaster.broadcast(printer)
    render turbo_stream: [
      turbo_stream.update('kiosk_dialog', partial: 'kiosk_clearances/done',
                                          locals: { job: @job, receipt_printed: result.cups_job_id.present? }),
      turbo_stream.replace(helpers.dom_id(printer, :kiosk), partial: 'kiosk/tile',
                                                            locals: { tile: KioskPresenter.for_printer(printer) })
    ]
  rescue JobClearPrintService::Error, CupsService::PrintError => e
    render :new, locals: dialog_locals.merge(error: e.message), status: :unprocessable_content
  end

  private

  def set_job
    @job = Job.includes(:printer).find(params.expect(:id))
  end

  def require_kiosk_clearable
    return head(:forbidden) unless can_clear_prints?
    return if @job.clearable? && KioskPresenter::CLEARABLE_STATUSES.include?(@job.status)

    # Frames paint a 200 for the dialog load; a rejected form submission needs a 422.
    render :gone, status: request.get? ? :ok : :unprocessable_content
  end

  def outcome
    params[:outcome].to_s == 'success' ? 'success' : 'failed'
  end

  # Other needs typed details, and the kiosk has no keyboard.
  def failure_reason
    params[:failure_reason].to_s.presence_in(kiosk_failure_reasons.keys)
  end

  def print_receipt?
    outcome == 'success' && LabelPrinter.default.present?
  end

  def kiosk_failure_reasons
    Job::CLEAR_FAILURE_REASONS.except('other')
  end

  def dialog_locals
    { job: @job, location: Setting.kiosk_clear_location, failure_reasons: kiosk_failure_reasons,
      receipt: LabelPrinter.default.present?, error: nil }
  end
end
