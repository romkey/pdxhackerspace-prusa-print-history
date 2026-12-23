require 'test_helper'

class PrintersHelperTest < ActionView::TestCase
  include ServiceEntriesHelper

  def label(**attributes)
    stuck_filament_label(Printer.new(**attributes))
  end

  test 'describes the last stuck filament detection answer' do
    freeze_time
    hour_ago = 1.hour.ago
    answered = "On (#{relative_timestamp(hour_ago)})"

    assert_nil label
    assert_equal 'Waiting for a reply', label(stuck_filament_asked_at: 1.minute.ago)
    assert_equal 'No reply to the last check', label(stuck_filament_asked_at: hour_ago)
    assert_equal answered, label(stuck_filament_detection: 'on', stuck_filament_asked_at: hour_ago,
                                 stuck_filament_answered_at: hour_ago)
    assert_equal "#{answered}, no reply to the last check",
                 label(stuck_filament_detection: 'on', stuck_filament_asked_at: 5.minutes.ago,
                       stuck_filament_answered_at: hour_ago)
  end

  test 'says when the last stuck filament check could not be sent, unless it was answered anyway' do
    freeze_time
    unsent = { stuck_filament_asked_at: 1.minute.ago, stuck_filament_unsent: true }

    assert_equal "The last check couldn't be sent", label(**unsent)
    assert_match(/\AOn \(.*\), the last check couldn't be sent\z/,
                 label(stuck_filament_detection: 'on', stuck_filament_answered_at: 1.hour.ago, **unsent))
    assert_match(/\AOn \([^,]*\)\z/,
                 label(stuck_filament_detection: 'on', stuck_filament_answered_at: Time.current, **unsent))
  end
end
