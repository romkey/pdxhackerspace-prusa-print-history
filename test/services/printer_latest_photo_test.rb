require 'test_helper'

class PrinterLatestPhotoTest < ActiveSupport::TestCase
  test 'uses the finished print photo rather than the idle one from before it started' do
    printer = printers(:prusa_xl)
    job = jobs(:active_xl)
    printer.photo_captures.create!(captured_at: 2.hours.ago)
    last = printer.photo_captures.create!(job: job, captured_at: 1.minute.ago)
    job.update!(status: 'finished', ended_at: Time.current)

    assert_equal last, PrinterLatestPhoto.for(printer)
    assert_not PrinterShowPresenter.new(printer).camera_offline?
  end
end
