require 'test_helper'

class ApplicationHelperTest < ActionView::TestCase
  test 'app_version reads VERSION file' do
    assert_equal Rails.root.join('VERSION').read.strip, app_version
  end

  test 'job_eta_label describes remaining time' do
    job = jobs(:active_xl)
    job.estimated_finish_at = 45.minutes.from_now

    assert_match(/Done in/, job_eta_label(job))
  end

  test 'github_repo_url points at the project repository' do
    assert_equal 'https://github.com/romkey/pdxhackerspace-prusa-print-history', github_repo_url
  end

  test 'footer defaults use the app name' do
    assert_equal '3D Printer History', app_name
    assert_match(/^3D Printer History v/, footer_text)
  end

  test 'dashboard_heading defaults to PDX Hackerspace' do
    Setting.dashboard_heading = nil

    assert_equal 'PDX Hackerspace', dashboard_heading
  end

  test 'printer_status_label reflects PrusaLink reachability' do
    printer = printers(:prusa_xl)
    printer.update!(prusalink_key: 'secret', prusalink_reachable: true, operational_state: 'idle')
    jobs(:active_xl).update!(status: 'finished', ended_at: 1.hour.ago)

    assert_equal 'idle', printer_status_label(printer)

    printer.update!(prusalink_reachable: false)

    assert_equal 'offline', printer_status_label(printer)
  end

  test 'printer_status_label says when the current print is waiting for a claim' do
    printer = printers(:prusa_xl)
    printer.update!(prusalink_key: 'secret', prusalink_reachable: true)
    jobs(:active_xl).update!(status: 'paused', owner: nil, claim_hold_at: 1.minute.ago)

    assert_equal 'paused · waiting for a claim', printer_status_label(printer)
  end

  test 'printer_idle_dot_class reflects PrusaLink reachability' do
    printer = printers(:prusa_xl)
    printer.update!(prusalink_key: 'secret', prusalink_reachable: true)

    assert_equal 'status-success', printer_idle_dot_class(printer)

    printer.update!(prusalink_reachable: false)

    assert_equal 'status-danger', printer_idle_dot_class(printer)
  end
end
