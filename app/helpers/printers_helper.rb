module PrintersHelper
  STUCK_FILAMENT_LABELS = { 'on' => 'On', 'off' => 'Off', 'unsupported' => 'Not supported' }.freeze
  STUCK_FILAMENT_REPLY_TIME = 2.minutes

  # The printer's last answer, or nil if it was never asked.
  def stuck_filament_label(printer)
    asked_at = printer.stuck_filament_asked_at
    return if asked_at.nil?

    answer = stuck_filament_answer(printer)
    return answer if answer && printer.stuck_filament_answered_at >= asked_at
    return [answer, "the last check couldn't be sent"].compact.join(', ').upcase_first if printer.stuck_filament_unsent?
    return answer || 'Waiting for a reply' if asked_at > STUCK_FILAMENT_REPLY_TIME.ago

    [answer, 'no reply to the last check'].compact.join(', ').upcase_first
  end

  private

  def stuck_filament_answer(printer)
    answered_at = printer.stuck_filament_answered_at
    return if answered_at.nil?

    "#{STUCK_FILAMENT_LABELS[printer.stuck_filament_detection]} (#{relative_timestamp(answered_at)})"
  end
end
