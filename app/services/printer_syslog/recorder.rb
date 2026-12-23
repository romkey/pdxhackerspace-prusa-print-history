module PrinterSyslog
  # Stores syslog messages in batches, so a chatty printer doesn't mean a database write per
  # line. While the database is away it holds on to the latest messages and tries again.
  class Recorder
    FLUSH_INTERVAL = 1.second
    FLUSH_SIZE = 200
    MAX_BUFFER = 10_000
    SENDERS_TTL = 30.seconds
    IDENTIFY_INTERVAL = 10.minutes

    def initialize
      @rows = []
      @continuity = Continuity.new
      @asked = {}
      @flushed_at = Time.current
    end

    def add(message, source: nil, at: Time.current)
      push(received_at: at, source_ip: source, mac: message.mac, severity: message.severity,
           component: message.component, text: message.text,
           problem: Interpreter.problem?(component: message.component, text: message.text, severity: message.severity),
           **@continuity.track(message))
    end

    # A datagram that isn't in the printers' format.
    def add_raw(data, source: nil, at: Time.current)
      push(received_at: at, source_ip: source, mac: nil, severity: nil, component: nil, text: Message.clean(data),
           problem: false, restarted: false, missed_before: 0)
    end

    def flush_if_due
      flush if @rows.size >= FLUSH_SIZE || (@rows.any? && @flushed_at <= FLUSH_INTERVAL.ago)
    end

    def flush
      return if @rows.empty?

      @flushed_at = Time.current
      Rails.application.executor.wrap { store(@rows) }
      @rows = []
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.error("[PrinterSyslog] keeping #{@rows.size} messages for later: #{e.class} #{e.message}")
    end

    private

    def push(row)
      @rows.shift if @rows.size >= MAX_BUFFER
      @rows << row
    end

    def store(rows)
      attributed = rows.map { |row| row.merge(printer_id: senders[row[:mac]]) }
      write(attributed)
      identify(attributed)
    rescue ActiveRecord::InvalidForeignKey
      # A printer was deleted since the senders were loaded.
      @senders = nil
      write(rows.map { |row| row.merge(printer_id: nil) })
    end

    def write(rows)
      PrinterSyslogMessage.transaction(requires_new: true) do
        PrinterSyslogMessage.insert_all!(rows) # rubocop:disable Rails/SkipsModelValidations
      end
    end

    def senders
      return @senders if @senders && @senders_loaded_at > SENDERS_TTL.ago

      @senders_loaded_at = Time.current
      @senders = Printer.where.not(syslog_mac: nil).pluck(:syslog_mac, :id).to_h
    end

    # Must not raise: the rows are stored by now, and would be stored again.
    def identify(rows)
      unknown = rows.select { |row| row[:printer_id].nil? && row[:mac] && row[:source_ip] }.uniq { |row| row[:mac] }
      unknown.each { |row| look_up(row[:mac], row[:source_ip]) }
    rescue StandardError => e
      Rails.logger.error("[PrinterSyslog] could not queue a sender lookup: #{e.class} #{e.message}")
    end

    def look_up(mac, source_ip)
      return if @asked[mac]&.after?(IDENTIFY_INTERVAL.ago)

      @asked[mac] = Time.current
      PrinterSyslogIdentifyJob.perform_later(mac, source_ip)
    end
  end
end
