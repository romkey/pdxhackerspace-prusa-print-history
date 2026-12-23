require 'test_helper'

class PrinterLogsControllerTest < ActionDispatch::IntegrationTest
  MAC = '10:9c:70:00:00:09'.freeze

  setup do
    @printer = printers(:prusa_mk4)
    @printer.update!(syslog_mac: '10:9c:70:00:00:01')
    log('powerpanic triggered', component: 'PowerPanic', problem: true, printer: @printer)
    log('Eth link went up', component: 'Network', printer: @printer)
    log('mystery 100%', component: 'Odd', mac: MAC, source_ip: '10.0.0.9')
  end

  def log(text, **)
    PrinterSyslogMessage.create!(text: text, severity: 6, received_at: Time.current, **)
  end

  test 'only admins can read or assign' do
    get printer_logs_path

    assert_redirected_to login_path

    login_as(users(:viewer))
    get printer_logs_path

    assert_response :forbidden
    post printer_log_senders_path, params: { mac: MAC, printer_id: @printer.id }

    assert_response :forbidden
  end

  test 'shows each message with its meaning and original text' do
    login_as(users(:admin))
    get printer_logs_path

    assert_select 'tbody tr', 3
    assert_select 'tbody tr', /The power failed\. Saving the print\..*powerpanic triggered/m
    assert_select '.card', /Unknown printer\s+10:9c:70:00:00:09/
  end

  test 'filters by printer, problems and text' do
    login_as(users(:admin))
    { { printer: @printer.id } => 2, { printer: @printer.id, show: 'problems' } => 1,
      { printer: 'unidentified' } => 1, { q: '100%' } => 1, { q: 'nope' } => 0 }.each do |filters, count|
      get printer_logs_path(filters)

      assert_select 'tbody tr', count
    end
  end

  test 'assigning an unknown sender moves its messages to the printer' do
    login_as(users(:admin))
    mini = printers(:prusa_mini)
    post printer_log_senders_path, params: { mac: MAC, printer_id: mini.id }

    assert_redirected_to printer_logs_path(printer: mini.id)
    assert_equal ['mystery 100%'], mini.syslog_messages.pluck(:text)

    post printer_log_senders_path, params: { mac: 'not a mac', printer_id: mini.id }

    assert_match(/must look like/, flash[:alert])
  end
end
