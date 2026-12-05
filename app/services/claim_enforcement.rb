# Claim enforcement (Setting.enforce_claims?): PrintStartHolds pauses a print that is still
# unclaimed and marks it (Job#paused_for_claim?). Once someone claims it, this continues it,
# unless it is also held for its filament. Each continue is reported to the optional webhook.
#
# Asking the printer to continue doesn't always take: a Bambu printer can still report the
# print running for a while after it was sent the pause, and refuses a resume until it has
# stopped; a printer may also not answer, or acknowledge the resume and stay paused. So a
# claim leaves the job marked (Job#claim_continue_pending?) until the poller sees it print
# again, and the poller asks again (PrinterPoller#retry_claim_continue) while the printer is
# still stopped, up to MAX_ATTEMPTS times. Then the app gives up and says so on the timeline.
class ClaimEnforcement
  MAX_ATTEMPTS = 5
  # A continue asked for this recently may still be on its way: don't send another.
  IN_FLIGHT_TIME = 60.seconds

  def self.release!(job, client: nil)
    new(job, client:).release!
  end

  def initialize(job, client: nil)
    @job = job
    @client = client
  end

  # Continues a held print once it has an owner; true when it sent the resume. Runs under a
  # row lock: the claim and the poll that paused the print can both ask for a release, and
  # only the first may resume it (the second finds the continue in flight).
  def release!
    @job.with_lock { continue_held_print? }
  end

  private

  def continue_held_print?
    return false unless claimed_and_held?
    return false if continue_in_flight?

    if !@job.active? || @job.filament_hold_at.present?
      drop_hold!
      return false
    end

    attempt_continue?
  end

  def attempt_continue?
    @job.update!(claim_continue_at: Time.current, claim_continue_attempts: @job.claim_continue_attempts + 1)
    control.resume
    continued!
    true
  rescue PrinterControl::NotAllowed, PrinterConnection::Error => e
    Rails.logger.warn("[ClaimEnforcement] couldn't continue job ##{@job.id} " \
                      "(attempt #{@job.claim_continue_attempts} of #{MAX_ATTEMPTS}): #{e.message}")
    give_up!(e.message) if @job.claim_continue_attempts >= MAX_ATTEMPTS
    false
  end

  def continued!
    Rails.logger.info("[ClaimEnforcement] sent resume for claimed job ##{@job.id} on #{@job.printer.name} " \
                      "(attempt #{@job.claim_continue_attempts})")
    from_status = @job.status
    @job.update!(claim_hold_at: nil, status: 'printing')
    return if already_reported_continue?

    record_continue!(from_status)
    ClaimEnforcementWebhookJob.perform_later(@job.id, ClaimEnforcementWebhook::CONTINUED, ['claimed'])
  end

  def claimed_and_held?
    @job.owner_id.present? && (@job.claim_held? || @job.paused_for_claim? || @job.claim_continue_pending?)
  end

  def continue_in_flight?
    @job.claim_continue_pending? && @job.claim_continue_at > IN_FLIGHT_TIME.ago
  end

  # A retry after the printer ignored the first resume adds no second "Claimed" event.
  def already_reported_continue?
    @job.events.where.not(reason: nil).recent.first&.reason == 'claim_continued'
  end

  # The poller compares against the latest event's to_status, so once the printer reports
  # printing it won't add a second, unexplained resume.
  def record_continue!(from_status)
    event = @job.events.create!(event_type: 'resumed', reason: 'claim_continued', from_status:,
                                to_status: 'printing', occurred_at: Time.current,
                                message: 'Continued automatically once it was claimed.')
    CaptureEventPhotoJob.perform_later(event.id) if @job.printer.camera_configured?
  end

  def give_up!(detail)
    Rails.logger.warn("[ClaimEnforcement] giving up continuing job ##{@job.id} on #{@job.printer.name}")
    drop_hold!
    @job.events.create!(event_type: 'status_changed', reason: 'claim_continue_failed', from_status: @job.status,
                        to_status: @job.status, occurred_at: Time.current,
                        message: "The printer didn't continue after #{MAX_ATTEMPTS} tries (#{detail}). " \
                                 'Resume it at the printer.')
  end

  def control
    PrinterControl.new(@job.printer, client: @client)
  end

  def drop_hold!
    @job.update!(claim_hold_at: nil, claim_continue_at: nil, claim_continue_attempts: 0)
  end
end
