require 'test_helper'

class KioskSettingsTest < ActiveSupport::TestCase
  test 'screensaver timing defaults to a minute each' do
    assert_equal({ delay: 60, duration: 60, gap: 60 }, Setting.screensaver_timing)
  end

  test 'screensaver minutes are whole, at least one and at most a day' do
    Setting.screensaver_delay_minutes = '0'
    Setting.screensaver_duration_minutes = '99999'
    Setting.screensaver_gap_minutes = 'soon'

    assert_equal 1, Setting.screensaver_delay_minutes
    assert_equal KioskSettings::SCREENSAVER_MAX_MINUTES, Setting.screensaver_duration_minutes
    assert_equal 1, Setting.screensaver_gap_minutes
  end

  test 'screensaver minutes with a leading zero read as decimal' do
    Setting.screensaver_delay_minutes = '08'
    Setting.screensaver_gap_minutes = '010'

    assert_equal [8, 10], [Setting.screensaver_delay_minutes, Setting.screensaver_gap_minutes]
  end
end
