require 'test_helper'

class KioskHelperTest < ActionView::TestCase
  test 'time left reads as hours and minutes' do
    assert_equal '<1m', kiosk_time_left(30)
    assert_equal '45m', kiosk_time_left((45 * 60) + 20)
    assert_equal '2h 05m', kiosk_time_left(2.hours.to_i + 5.minutes.to_i)
    assert_equal '26h 00m', kiosk_time_left(26.hours.to_i)
  end
end
