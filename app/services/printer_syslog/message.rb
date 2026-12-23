module PrinterSyslog
  # One RFC 5424 line as Prusa's Buddy firmware sends it:
  #   <14>1 - 10:9c:70:00:00:01 buddy Marlin - [metrics@64164 v="5" msg="7" tm="123"] text
  # mac is the hostname field, where the firmware puts its MAC address. sequence counts
  # messages since the printer started, and uptime is the microseconds since then.
  class Message
    PATTERN = /\A<(?<pri>\d{1,3})>1 \S+ (?<mac>\S+) \S+ (?<component>\S+) \S+ (?<data>-|\[[^\]]*\]) ?(?<text>.*)\z/m
    METRICS = /\Amsg=\d+,tm=-?\d+,v=\d+ /

    attr_reader :severity, :mac, :component, :text, :sequence, :uptime

    # Returns nil for anything that isn't such a line.
    def self.parse(data)
      match = PATTERN.match(clean(data))
      match && new(match)
    end

    # PostgreSQL text can't hold NUL bytes or invalid UTF-8.
    def self.clean(data)
      data.to_s.dup.force_encoding(Encoding::UTF_8).scrub.delete("\0").strip
    end

    def initialize(match)
      @severity = match[:pri].to_i % 8
      @mac = match[:mac].downcase
      @component = match[:component]
      @text = match[:text].strip
      @sequence = match[:data][/ msg="(\d+)"/, 1]&.to_i
      @uptime = match[:data][/ tm="(\d+)"/, 1]&.to_i
    end

    # Telemetry metrics rather than a log line: the printer's Metrics Port was set to ours.
    def metrics?
      component == '-' && METRICS.match?(text)
    end
  end
end
