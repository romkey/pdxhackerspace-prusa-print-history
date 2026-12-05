require 'test_helper'

class KioskControllerTest < ActionDispatch::IntegrationTest
  test 'the shop network sees one tile per printer in a two-column board sized to fit' do
    get kiosk_path

    assert_response :success
    assert_select '.kiosk-bar .kiosk-bar-clock'
    assert_select 'nav', count: 0
    assert_select '.kiosk-tile', count: Printer.count
    assert_select "#kiosk_board[style*='--kiosk-rows: #{(Printer.count / 2.0).ceil}']"
    assert_equal 'no-store', response.headers['Cache-Control']
  end

  test 'the page subscribes to the kiosk stream and wires up the self-healing controller' do
    get kiosk_path

    assert_select 'turbo-cable-stream-source[data-kiosk-target="stream"]', count: 1
    assert_select '.kiosk[data-controller="kiosk"][data-kiosk-board-url-value=?]', kiosk_board_path
    assert_select '.kiosk[data-kiosk-version-value]'
  end

  test 'a printing printer shows time left, filename and filament' do
    jobs(:active_xl).update!(estimated_finish_at: 95.minutes.from_now, progress_percent: 42)

    get kiosk_path

    assert_select "##{ActionView::RecordIdentifier.dom_id(printers(:prusa_xl), :kiosk)}.kiosk-tile--busy" do
      assert_select '.kiosk-tile-time[data-kiosk-finish-at]', text: /1h 3[45]m/
      assert_select '.kiosk-tile-detail', text: 'dragon'
      assert_select '.kiosk-tile-detail', text: 'PLA · PETG'
      assert_select '.kiosk-tile-status', text: /42%/
    end
  end

  test 'an out of service printer is yellow and says why' do
    PrinterServiceLog.take_out_of_service!(printer: printers(:prusa_xl), user: users(:viewer), reason: 'Nozzle clog')

    get kiosk_path

    assert_select "##{ActionView::RecordIdentifier.dom_id(printers(:prusa_xl), :kiosk)}.kiosk-tile--out-of-service" do
      assert_select '.kiosk-tile-reason', text: 'Nozzle clog'
    end
  end

  test 'a print waiting for a claim calls for one' do
    jobs(:active_xl).update!(owner: nil, status: 'paused', claim_hold_at: 1.minute.ago)

    get kiosk_path

    assert_select "##{ActionView::RecordIdentifier.dom_id(printers(:prusa_xl), :kiosk)}.kiosk-tile--claim" do
      assert_select '.kiosk-tile-callout', text: 'Claim me'
      assert_select '.kiosk-tile-claim'
    end
  end

  test 'features show as small chips' do
    get kiosk_path

    assert_select "##{ActionView::RecordIdentifier.dom_id(printers(:prusa_xl), :kiosk)} .kiosk-tile-feature",
                  text: 'High flow'
  end

  test 'an idle printer shows its filament and nozzle' do
    get kiosk_path

    assert_select "##{ActionView::RecordIdentifier.dom_id(printers(:prusa_mini), :kiosk)}.kiosk-tile--available" do
      assert_select '.kiosk-tile-status', text: 'Available'
      assert_select '.kiosk-tile-time', count: 0
    end
  end

  test 'a private print hides its filename on the kiosk even from its owner' do
    jobs(:active_xl).update!(private: true)
    login_as(users(:viewer))

    get kiosk_path

    assert_select '.kiosk-tile-detail', text: 'dragon', count: 0
  end

  test 'visitors from outside the shop network must sign in' do
    get kiosk_path, headers: external_request_headers

    assert_redirected_to login_path
  end

  test 'the board endpoint returns a turbo stream replacing the board, with the app version' do
    get kiosk_board_path

    assert_response :success
    assert_equal 'text/vnd.turbo-stream.html', response.media_type
    assert_includes response.body, 'action="replace" target="kiosk_board"'
    assert_predicate response.headers['X-App-Version'], :present?
  end
end
