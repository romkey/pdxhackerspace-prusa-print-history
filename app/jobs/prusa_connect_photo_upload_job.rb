class PrusaConnectPhotoUploadJob < ApplicationJob
  # Prusa Connect shows the last upload as the live view, so a delayed or retried job must not
  # send an old photo.
  MAX_PHOTO_AGE = 5.minutes

  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(printer_id, attachable_type, attachable_id)
    printer = Printer.find(printer_id)
    attachable = attachable_type.constantize.find(attachable_id)
    attachment = attachment_for(attachable)
    return unless attachment&.attached?
    return if attachment.created_at < MAX_PHOTO_AGE.ago

    PrusaConnect::PhotoUpload.upload!(
      printer,
      body: attachment.download,
      content_type: attachment.content_type
    )
  end

  private

  def attachment_for(attachable)
    case attachable
    when PhotoCapture then attachable.image
    when JobEvent then attachable.photo
    end
  end
end
