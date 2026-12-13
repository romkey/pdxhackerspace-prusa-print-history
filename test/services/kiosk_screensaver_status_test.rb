require 'test_helper'

class KioskScreensaverStatusTest < ActiveSupport::TestCase
  def add_image(enabled: true)
    KioskScreensaverImage.create!(enabled:, image: { io: StringIO.new('png'), filename: 'cat.png',
                                                     content_type: 'image/png' })
  end

  def finish_and_clear_running_prints
    Job.where(status: Job::ACTIVE_STATUSES).find_each do |job|
      job.update!(status: 'finished', ended_at: Time.current, cleared_at: Time.current)
    end
  end

  setup do
    jobs(:finished_old).update!(cleared_at: 40.days.ago)
  end

  test 'a running print holds the screensaver up and is named' do
    add_image
    status = KioskScreensaverStatus.new

    assert_not status.ready?
    assert_includes status.blockers.map(&:printer_name), printers(:prusa_xl).name
    assert_equal 'printing', status.blockers.find { |b| b.printer_name == printers(:prusa_xl).name }.reason
  end

  test 'ready once every printer is idle and an image is in use' do
    add_image
    finish_and_clear_running_prints

    assert_predicate KioskScreensaverStatus.new, :ready?
  end

  test 'paused images do not count' do
    add_image(enabled: false)
    finish_and_clear_running_prints
    status = KioskScreensaverStatus.new

    assert_not status.ready?
    assert_equal [0, 1], [status.enabled_images, status.total_images]
    assert_empty status.blockers
  end

  test 'an available printer with a print to clear says so; an offline one does not block' do
    add_image
    finish_and_clear_running_prints
    jobs(:finished_old).update!(cleared_at: nil, status: 'error')
    printers(:prusa_xl).update!(prusalink_key: 'secret', prusalink_reachable: false)
    status = KioskScreensaverStatus.new

    reasons = status.blockers.to_h { |blocker| [blocker.printer_name, blocker.reason] }

    assert_not reasons.key?(printers(:prusa_xl).name)
    assert_equal 'error, waiting to be cleared', reasons[printers(:prusa_mini).name]
  end

  test 'no printers is not ready' do
    add_image
    status = KioskScreensaverStatus.new(presenter: KioskPresenter.new(printers: Printer.none))

    assert_predicate status, :no_printers?
    assert_not status.ready?
  end
end
