require 'test_helper'

class JobNotificationPhotoTest < ActiveSupport::TestCase
  setup do
    @job = jobs(:active_xl)
  end

  test 'attaches a recent progress photo' do
    capture = attach_progress_photo(captured_at: 1.minute.ago)

    assert_equal capture.image.blob, JobNotificationPhoto.attachment_for(@job).blob
  end

  test 'leaves out a progress photo taken long before a running job notification' do
    attach_progress_photo(captured_at: 10.minutes.ago)

    assert_nil JobNotificationPhoto.attachment_for(@job)
  end

  test 'judges a finished job photo against when the job ended' do
    attach_progress_photo(captured_at: 2.hours.ago)
    @job.update!(status: 'finished', ended_at: 2.hours.ago + 1.minute)

    assert_not_nil JobNotificationPhoto.attachment_for(@job)

    @job.update!(ended_at: 1.hour.ago)

    assert_nil JobNotificationPhoto.attachment_for(@job)
  end

  private

  def attach_progress_photo(captured_at:)
    capture = @job.photo_captures.create!(printer: @job.printer, captured_at: captured_at)
    capture.image.attach(io: StringIO.new('JPEG'), filename: 'progress.jpg', content_type: 'image/jpeg')
    capture
  end
end
