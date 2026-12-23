# Enqueued by the syslog sidecar when a printer answers StuckFilamentCheck's question.
class StuckFilamentReplyJob < ApplicationJob
  queue_as :default

  def perform(token, state, mac = nil)
    StuckFilamentCheck.answer!(token, state, mac: mac)
  end
end
