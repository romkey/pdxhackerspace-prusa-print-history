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
  def release!
    return false unless claimed_and_held?

    if !@job.active? || @job.filament_hold_at.present?
      drop_hold!
      return false
    end

    control.resume
    Rails.logger.info("[ClaimEnforcement] sent resume for claimed job ##{@job.id} on #{@job.printer.name}")
    @job.update!(claim_hold_at: nil)
    record_continue!
    ClaimEnforcementWebhookJob.perform_later(@job.id, ClaimEnforcementWebhook::CONTINUED, ['claimed'])
    true
  rescue PrinterControl::NotAllowed => e
    Rails.logger.warn("[ClaimEnforcement] not continuing job ##{@job.id}: #{e.message}")
    drop_hold!
    false
  end

  private

  def claimed_and_held?
    @job.owner_id.present? && (@job.claim_held? || @job.paused_for_claim?)
  end

  # The poller compares against the latest event's to_status, so once the printer reports
  # printing it won't add a second, unexplained resume.
  def record_continue!
    event = @job.events.create!(event_type: 'resumed', reason: 'claim_continued', from_status: @job.status,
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
