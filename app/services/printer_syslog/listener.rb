require 'socket'

module PrinterSyslog
  # The syslog sidecar's main loop (bin/rails syslog:listen): receives UDP syslog from the
  # printers, records all of it, and hands each stuck filament answer to a job.
  class Listener
    # Port the Buddy firmware sends syslog to unless told otherwise.
    DEFAULT_PORT = 13_514
    MAX_DATAGRAM = 2048
    POLL_SECONDS = 1

    def initialize(host: '0.0.0.0', port: DEFAULT_PORT, matcher: ReplyMatcher.new, recorder: Recorder.new)
      @host = host
      @port = port
      @matcher = matcher
      @recorder = recorder
    end

    def run
      socket = UDPSocket.new
      socket.bind(@host, @port)
      Rails.logger.info("[PrinterSyslog] listening on udp #{@host}:#{@port}")
      loop do
        receive_from(socket) if socket.wait_readable(POLL_SECONDS)
        @recorder.flush_if_due
      end
    ensure
      @recorder.flush
      socket&.close
    end

    def receive_from(socket)
      data, sender = socket.recvfrom(MAX_DATAGRAM)
      handle(data, source: sender.last)
    end

    # One bad datagram, or Redis being away for a moment, must not stop the listener.
    def handle(data, source: nil)
      message = Message.parse(data)
      return @recorder.add_raw(data, source: source) if message.nil?
      return warn_about_metrics(message) if message.metrics?

      @recorder.add(message, source: source)
      reply = @matcher.receive(message, source: source)
      StuckFilamentReplyJob.perform_later(reply.token, reply.state, message.mac) if reply
    rescue StandardError => e
      Rails.logger.error("[PrinterSyslog] could not handle a message: #{e.class} #{e.message}")
    end

    private

    # Several packets a second per printer, and not log messages, so they aren't stored.
    def warn_about_metrics(message)
      return if @warned_about_metrics

      @warned_about_metrics = true
      Rails.logger.warn("[PrinterSyslog] ignoring telemetry metrics from #{message.mac}: " \
                        'its Metrics Port should differ from its Syslog Port')
    end
  end
end
