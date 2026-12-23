module PrinterSyslog
  # Follows each printer's message counter and clock, to tell when it restarted or when some
  # of its messages were lost on the way (UDP doesn't guarantee delivery).
  class Continuity
    # Clock going back this many microseconds means a restart, not packets out of order.
    RESTART_THRESHOLD = 5_000_000
    MAX_MISSED = 1_000_000
    NOTHING = { restarted: false, missed_before: 0 }.freeze

    def initialize
      @last = {}
    end

    def track(message)
      return NOTHING if message.sequence.nil? || message.uptime.nil?

      previous = @last[message.mac]
      return remember(message, NOTHING) if previous.nil?
      return remember(message, NOTHING.merge(restarted: true)) if restarted?(message, previous)
      return NOTHING if message.sequence <= previous.sequence # arrived late

      missed = message.sequence - previous.sequence - 1
      remember(message, NOTHING.merge(missed_before: [missed, MAX_MISSED].min))
    end

    private

    def restarted?(message, previous)
      message.uptime < previous.uptime - RESTART_THRESHOLD
    end

    def remember(message, result)
      @last[message.mac] = message
      result
    end
  end
end
