require 'test_helper'

class PrinterCameraHealthTest < ActiveSupport::TestCase
  setup do
    @printer = printers(:prusa_xl)
    @now = Time.current
  end

  test 'a first failure starts the clock without logging a problem' do
    assert_no_difference -> { ServiceEntry.count } do
      PrinterCameraHealth.record_failure!(@printer, at: @now)
    end

    assert_in_delta @now, @printer.reload.camera_failing_since, 1
  end

  test 'failures past the stale window open one automatic problem' do
    PrinterCameraHealth.record_failure!(@printer, at: @now - 4.minutes)

    assert_difference -> { @printer.service_entries.open.count } => 1 do
      PrinterCameraHealth.record_failure!(@printer, at: @now)
      PrinterCameraHealth.record_failure!(@printer, at: @now + 1.minute)
    end

    issue = @printer.reload.camera_issue

    assert issue.automatic?
    assert_nil issue.user
    assert_equal PrinterCameraHealth::SUMMARY, issue.summary
  end

  test 'the stale window follows the setting' do
    Setting.camera_stale_minutes = 10
    PrinterCameraHealth.record_failure!(@printer, at: @now - 4.minutes)

    assert_no_difference -> { ServiceEntry.count } do
      PrinterCameraHealth.record_failure!(@printer, at: @now)
    end
  end

  test 'a good snapshot resolves the problem and clears the clock' do
    PrinterCameraHealth.record_failure!(@printer, at: @now - 4.minutes)
    PrinterCameraHealth.record_failure!(@printer, at: @now)
    issue = @printer.reload.camera_issue

    PrinterCameraHealth.record_success!(@printer, at: @now + 1.minute)

    assert issue.reload.resolved_problem?
    assert_nil issue.resolved_by
    assert_nil @printer.reload.camera_failing_since
    assert_nil @printer.camera_issue
  end

  test 'a problem someone resolved by hand is not reopened while the camera stays down' do
    PrinterCameraHealth.record_failure!(@printer, at: @now - 4.minutes)
    PrinterCameraHealth.record_failure!(@printer, at: @now)
    PrinterServiceLog.resolve_problem!(@printer.reload.camera_issue, user: users(:admin))

    assert_no_difference -> { ServiceEntry.count } do
      PrinterCameraHealth.record_failure!(@printer, at: @now + 1.minute)
    end

    assert_nothing_raised { PrinterCameraHealth.record_success!(@printer, at: @now + 2.minutes) }
    assert_nil @printer.reload.camera_issue
  end

  test 'a printer with no camera URL that never produced a photo is left alone' do
    @printer.update!(camera_url: nil, prusalink_key: 'k')
    @printer.photo_captures.destroy_all

    PrinterCameraHealth.record_failure!(@printer, at: @now - 10.minutes)
    PrinterCameraHealth.record_failure!(@printer, at: @now)

    assert_nil @printer.reload.camera_failing_since
    assert_equal 0, @printer.service_entries.count
  end
end
