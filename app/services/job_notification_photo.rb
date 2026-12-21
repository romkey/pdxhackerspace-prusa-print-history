class JobNotificationPhoto
  def self.attachment_for(job)
    new(job).attachment
  end

  def initialize(job)
    @job = job
  end

  def attachment
    progress_image || event_image || preview_image
  end

  private

  # The newest progress photo, unless the camera had already stopped answering by the time the
  # job ended (or now, for a running job): then it shows the bed as it was, not as it is.
  def progress_image
    presenter = JobPhotosPresenter.new(@job)
    capture = presenter.final_photo || presenter.progress_photos.last
    return unless capture&.image&.attached?
    return if capture.stale?(cutoff: PhotoCapture.stale_cutoff(at: reference_time))

    capture.image
  end

  def reference_time
    return Time.current if @job.active?

    @job.ended_at || Time.current
  end

  def event_image
    event = @job.events.where(event_type: %w[finished cancelled]).order(occurred_at: :desc).first
    event&.photo if event&.photo&.attached?
  end

  def preview_image
    @job.preview_image if @job.preview_image.attached?
  end
end
