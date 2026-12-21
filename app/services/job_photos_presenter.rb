class JobPhotosPresenter
  attr_reader :job

  def initialize(job)
    @job = job
  end

  def progress_photos
    @progress_photos ||= job.photo_captures.progress.chronological.includes(image_attachment: :blob).to_a
  end

  def initial_photo
    progress_photos.first
  end

  def final_photo
    progress_photos.last if progress_photos.size > 1
  end

  def browse_photos
    progress_photos.size > 2 ? progress_photos[1..-2] : []
  end

  def photos?
    progress_photos.any?
  end

  def latest_photo_label
    return 'Job finish' unless job.active?

    camera_offline? ? 'Last photo' : 'Current'
  end

  def snapshot_photo
    progress_photos.last
  end

  # A running job's newest photo is meant to be the live view, so it is withheld once stale.
  def snapshot_attached?
    snapshot_photo&.image&.attached? && !camera_offline?
  end

  # The job is running but its newest photo is too old: the camera has stopped answering.
  def camera_offline?
    job.active? && snapshot_photo.present? && snapshot_photo.stale?
  end
end
