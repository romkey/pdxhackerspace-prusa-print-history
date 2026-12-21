class PhotoCapture < ApplicationRecord
  belongs_to :printer
  belongs_to :job, optional: true
  belongs_to :job_event, optional: true

  has_one_attached :image

  validates :captured_at, presence: true

  scope :chronological, -> { order(:captured_at) }
  scope :reverse_chronological, -> { reorder(captured_at: :desc) }
  scope :progress, -> { where(job_event_id: nil).where.not(job_id: nil) }
  scope :idle, -> { where(job_id: nil, job_event_id: nil) }

  # Photos taken before this are too old to pass off as what the camera sees now.
  def self.stale_cutoff(at: Time.current)
    at - Setting.camera_stale_minutes.minutes
  end

  # A photo older than the camera staleness window: the camera has stopped answering, so
  # this is no longer a picture of the bed. Pass `cutoff` to compare many photos at once.
  def stale?(cutoff: self.class.stale_cutoff)
    captured_at < cutoff
  end

  def fresh?(cutoff: self.class.stale_cutoff) = !stale?(cutoff:)

  def progress?
    job_id.present? && job_event_id.nil?
  end

  def idle?
    job_id.nil? && job_event_id.nil?
  end
end
