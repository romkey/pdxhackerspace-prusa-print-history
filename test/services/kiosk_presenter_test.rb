require 'test_helper'

class KioskPresenterTest < ActiveSupport::TestCase
  def tile_for(printer)
    KioskPresenter.new.tiles.find { |tile| tile.printer == printer }
  end

  setup do
    jobs(:finished_old).update!(cleared_at: 40.days.ago)
  end

  test 'an idle reachable printer is available and lists its heads' do
    tile = tile_for(printers(:prusa_mini))

    assert_equal 'available', tile.state
    assert_not tile.active?
  end

  test 'a printing job makes the tile busy with a countdown and the job filament' do
    jobs(:active_xl).update!(estimated_finish_at: 10.minutes.from_now, progress_percent: 55.6)
    tile = tile_for(printers(:prusa_xl))

    assert_equal 'busy', tile.state
    assert_in_delta 600, tile.seconds_left, 5
    assert_equal 56, tile.progress_percent
    assert_equal 'dragon', tile.filename
    assert_equal 'PLA · PETG', tile.filament_label
    assert_equal '0.4 · 0.6 mm', tile.nozzle_label
  end

  test 'a countdown never goes negative' do
    jobs(:active_xl).update!(estimated_finish_at: 5.minutes.ago)

    assert_equal 0, tile_for(printers(:prusa_xl)).seconds_left
  end

  test 'attention and error states get their own colors' do
    assert_equal 'attention', tile_for(printers(:prusa_mk4)).state

    jobs(:orphaned_active).update!(status: 'error')

    assert_equal 'error', tile_for(printers(:prusa_mk4)).state
  end

  test 'unreachable and out of service printers show no job details' do
    printers(:prusa_xl).update!(prusalink_key: 'secret', prusalink_reachable: false)
    tile = tile_for(printers(:prusa_xl))

    assert_equal 'offline', tile.state
    assert_not tile.active?
    assert_nil tile.filename

    printers(:prusa_xl).update!(prusalink_reachable: true, out_of_service_since: Time.current)

    assert_equal 'out-of-service', tile_for(printers(:prusa_xl)).state
  end

  test 'an out of service printer gives the reason it was taken out' do
    PrinterServiceLog.take_out_of_service!(printer: printers(:prusa_xl), user: users(:viewer),
                                           reason: 'Bed heater fault')
    tile = tile_for(printers(:prusa_xl))

    assert_equal 'out-of-service', tile.state
    assert_equal 'Bed heater fault', tile.outage_reason
    assert_nil tile_for(printers(:prusa_mini)).outage_reason
  end

  test 'an unclaimed print is noted, and stands out where claims are enforced' do
    jobs(:active_xl).update!(owner: nil)
    tile = tile_for(printers(:prusa_xl))

    assert tile.unclaimed?
    assert_not tile.claim_enforced?
    assert_equal 'Unclaimed', tile.claim_note

    Setting.enforce_claims = true
    tile = tile_for(printers(:prusa_xl))

    assert tile.claim_enforced?
    assert_match(/will pause/, tile.claim_note)
  end

  test 'a print paused for a claim gets the claim state' do
    jobs(:active_xl).update!(owner: nil, status: 'paused', claim_hold_at: 1.minute.ago)
    tile = tile_for(printers(:prusa_xl))

    assert_equal 'claim', tile.state
    assert_equal 'Waiting for a claim', tile.state_label
    assert tile.active?
  end

  test 'a claimed print has no claim note' do
    assert_nil tile_for(printers(:prusa_xl)).claim_note
  end

  test 'hardware features are listed' do
    printers(:prusa_xl).update!(ventilation: true, hardened_nozzle: true)

    assert_equal ['Ventilated', 'Hardened nozzle', 'High flow'], tile_for(printers(:prusa_xl)).features
    assert_empty tile_for(printers(:prusa_mini)).features
  end

  test 'a private print never shows its filename' do
    jobs(:active_xl).update!(private: true)

    assert_nil tile_for(printers(:prusa_xl)).filename
  end

  test 'a finished print still on the bed is done and can be cleared' do
    jobs(:finished_old).update!(cleared_at: nil)
    tile = tile_for(printers(:prusa_mini))

    assert_equal 'done', tile.state
    assert_equal 'Print done', tile.state_label
    assert tile.clearable?
    assert_not tile.idle?
    assert_not tile.active?
    assert_nil tile.seconds_left
    assert_equal 'badge', tile.filename
    assert_not tile.unclaimed_done?
    assert_nil tile.claim_note
  end

  test 'an unclaimed finished print is flagged' do
    jobs(:finished_old).update!(cleared_at: nil, owner: nil)
    tile = tile_for(printers(:prusa_mini))

    assert tile.unclaimed_done?
    assert_equal 'Unclaimed', tile.claim_note
  end

  test 'a running print is not clearable from the kiosk, and only idle tiles are idle' do
    assert_not tile_for(printers(:prusa_xl)).clearable?
    assert_not tile_for(printers(:prusa_xl)).idle?
    assert tile_for(printers(:prusa_mini)).idle?
    assert_not tile_for(printers(:prusa_mini)).clearable?
  end

  test 'a print on an out of service printer can still be cleared, and the printer counts as idle' do
    jobs(:finished_old).update!(cleared_at: nil)
    printers(:prusa_mini).update!(out_of_service_since: Time.current)
    tile = tile_for(printers(:prusa_mini))

    assert_equal 'out-of-service', tile.state
    assert tile.idle?
    assert tile.clearable?
  end

  test 'an offline printer counts as idle even with a print left on it' do
    jobs(:active_xl).update!(status: 'error', ended_at: 1.minute.ago)
    printers(:prusa_xl).update!(prusalink_key: 'secret', prusalink_reachable: false)
    tile = tile_for(printers(:prusa_xl))

    assert_equal 'offline', tile.state
    assert tile.clearable?
    assert tile.idle?
  end

  test 'rows split the fleet into two columns' do
    assert_equal (Printer.count / 2.0).ceil, KioskPresenter.new.rows
  end
end
