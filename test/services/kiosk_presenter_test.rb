require 'test_helper'

class KioskPresenterTest < ActiveSupport::TestCase
  def tile_for(printer)
    KioskPresenter.new.tiles.find { |tile| tile.printer == printer }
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

  test 'a private print never shows its filename' do
    jobs(:active_xl).update!(private: true)

    assert_nil tile_for(printers(:prusa_xl)).filename
  end

  test 'rows split the fleet into two columns' do
    assert_equal (Printer.count / 2.0).ceil, KioskPresenter.new.rows
  end
end
