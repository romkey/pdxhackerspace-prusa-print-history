require 'test_helper'

class KioskClearancesControllerTest < ActionDispatch::IntegrationTest
  NO_NOTIFICATION = JobNotificationService::Result.new(email_sent: false, slack_sent: false, errors: [])

  setup do
    @job = jobs(:finished)
    jobs(:active_xl).update!(status: 'finished', cleared_at: 1.hour.ago)
  end

  test 'the dialog names the printer and offers the location and the failure reasons' do
    Setting.kiosk_clear_location = 'Pickup shelf'

    get kiosk_clear_path(@job)

    assert_response :success
    assert_select 'turbo-frame#kiosk_dialog' do
      assert_select '.kiosk-dialog-title', text: "Clear the print on #{@job.printer.name}"
      assert_select 'form[action=?] button', kiosk_clear_path(@job), text: 'Clear to Pickup shelf'
      assert_select 'button', text: 'Spaghetti'
      assert_select 'button', text: 'Printer jammed'
      assert_select 'button', text: 'Other', count: 0
      assert_select 'button[data-action="kiosk#closeDialog"]', text: 'Cancel'
    end
  end

  test 'the dialog shows the clearing instructions when set' do
    get kiosk_clear_path(@job)

    assert_select '.kiosk-dialog-instructions', count: 0

    Setting.clear_instructions = "Flex the sheet.\n\nShelf by the door."
    get kiosk_clear_path(@job)

    assert_select '.kiosk-dialog-instructions p', count: 2
    assert_select '.kiosk-dialog-instructions', text: /Shelf by the door/
  end

  test 'clearing to the location clears the print and prints a receipt' do
    printed = nil
    JobLabelPrintService.stub(:call, lambda { |job:, label_printer:|
      printed = [job, label_printer]
      'cups-7'
    }) do
      JobNotificationService.stub(:notify_print_cleared, NO_NOTIFICATION) do
        post kiosk_clear_path(@job), params: { outcome: 'success' }, as: :turbo_stream
      end
    end

    assert_response :success
    assert_equal 'text/vnd.turbo-stream.html', response.media_type
    assert_equal [@job, label_printers(:front_desk)], printed
    assert_predicate @job.reload, :cleared?
    assert_equal 'success', @job.clear_outcome
    assert_includes response.body, 'target="kiosk_dialog"'
    assert_includes response.body, "target=\"#{ActionView::RecordIdentifier.dom_id(@job.printer, :kiosk)}\""
    assert_includes response.body, 'Your receipt is printing.'
  end

  test 'a failure clears the print as failed without a receipt' do
    JobLabelPrintService.stub(:call, ->(**) { flunk 'no receipt for a failure' }) do
      JobNotificationService.stub(:notify_print_cleared, NO_NOTIFICATION) do
        post kiosk_clear_path(@job), params: { outcome: 'failed', failure_reason: 'spaghetti' }, as: :turbo_stream
      end
    end

    assert_response :success
    @job.reload

    assert_equal 'failed', @job.clear_outcome
    assert_equal 'spaghetti', @job.clear_failure_reason
    assert_includes response.body, 'Marked failed: Spaghetti.'
  end

  test 'a receipt that will not print leaves the print uncleared and says so' do
    JobLabelPrintService.stub(:call, ->(**) { raise CupsService::PrintError, 'Printer offline.' }) do
      post kiosk_clear_path(@job), params: { outcome: 'success' }, as: :turbo_stream
    end

    assert_response :unprocessable_content
    assert_not_predicate @job.reload, :cleared?
    assert_select '.kiosk-dialog-error', text: /Printer offline\./
  end

  test 'without a label printer the print clears with no receipt' do
    LabelPrinter.delete_all

    JobNotificationService.stub(:notify_print_cleared, NO_NOTIFICATION) do
      post kiosk_clear_path(@job), params: { outcome: 'success' }, as: :turbo_stream
    end

    assert_response :success
    assert_predicate @job.reload, :cleared?
  end

  test 'an already cleared or still running print cannot be cleared here' do
    @job.update!(cleared_at: 1.minute.ago)
    get kiosk_clear_path(@job)

    assert_response :success
    assert_select 'turbo-frame#kiosk_dialog .kiosk-dialog-detail', text: 'This print has already been cleared.'

    running = jobs(:orphaned_active)
    running.update!(status: 'printing')
    post kiosk_clear_path(running), params: { outcome: 'success' }

    assert_response :unprocessable_content
    assert_not_predicate running.reload, :cleared?
  end

  test 'visitors from outside the shop network must sign in' do
    post kiosk_clear_path(@job), params: { outcome: 'success' }, headers: external_request_headers

    assert_redirected_to login_path
    assert_not_predicate @job.reload, :cleared?
  end
end
