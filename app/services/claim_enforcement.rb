# Claim enforcement (Setting.enforce_claims?): PrintStartHolds pauses a print that is still
# unclaimed and marks it (Job#paused_for_claim?). Once someone claims it, this continues it,
# unless it is also held for its filament. Each continue is reported to the optional webhook.
class ClaimEnforcement
  def self.release!(job, client: nil)
    new(job, client:).release!
  end

  def initialize(job, client: nil)
    @job = job
    @client = client
  end

  # Continues a held print once it has an owner. Connection errors propagate so the caller
  # (ClaimHoldReleaseJob) can retry; a print that is no longer paused just loses its hold.
  # Runs under a row lock: the claim and the poll that paused the print can both ask for a
  # release, and only the first may resume it (it marks the job printing, so the second
  # finds nothing held).
  def release!
    @job.with_lock { continued_held_print? }
  rescue PrinterControl::NotAllowed => e
    Rails.logger.warn("[ClaimEnforcement] not continuing job ##{@job.id}: #{e.message}")
    drop_hold!
    false
  end

  private

  # Continues the print if it is still claimed and held; true when it sent the resume.
  def continued_held_print?
    return false unless claimed_and_held?

    if !@job.active? || @job.filament_hold_at.present?
      drop_hold!
      return false
    end

    control.resume
    Rails.logger.info("[ClaimEnforcement] sent resume for claimed job ##{@job.id} on #{@job.printer.name}")
    from_status = @job.status
    @job.update!(claim_hold_at: nil, status: 'printing')
    record_continue!(from_status)
    ClaimEnforcementWebhookJob.perform_later(@job.id, ClaimEnforcementWebhook::CONTINUED, ['claimed'])
    true
  end

  def claimed_and_held?
    @job.owner_id.present? && (@job.claim_held? || @job.paused_for_claim?)
  end

  # The poller compares against the latest event's to_status, so once the printer reports
  # printing it won't add a second, unexplained resume.
  def record_continue!(from_status)
    event = @job.events.create!(event_type: 'resumed', reason: 'claim_continued', from_status:,
                                to_status: 'printing', occurred_at: Time.current,
                                message: 'Continued automatically once it was claimed.')
    CaptureEventPhotoJob.perform_later(event.id) if @job.printer.camera_configured?
  end

  def control
    PrinterControl.new(@job.printer, client: @client)
  end

  def drop_hold!
    @job.update!(claim_hold_at: nil)
  end
end
