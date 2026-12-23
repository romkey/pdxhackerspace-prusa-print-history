module PrinterSyslog
  # Explains a syslog message: which part of the printer it's about, what it means when that's
  # known (Rules), and whether it is worth an admin's attention. The firmware's own severity
  # isn't enough for that: it logs a power failure as information.
  class Interpreter
    Result = Data.define(:area, :meaning, :tone)

    AREAS = {
      'Marlin' => 'Motion and heating', 'MarlinServer' => 'Print control', 'MarlinClient' => 'Print control',
      'PRUSA_GCODE' => 'Print control', 'MediaPrefetch' => 'Print file', 'PRUSA_PACK_READER' => 'Print file',
      'transfers' => 'File transfers', 'FileSystem' => 'Storage', 'USBHost' => 'USB drive', 'USBDevice' => 'USB port',
      'connect' => 'Prusa Connect', 'socket' => 'Network', 'httpc' => 'Network', 'Network' => 'Network',
      'Ping' => 'Network', 'ESPIF' => 'Wi-Fi', 'FSensor' => 'Filament sensor', 'MMU2' => 'MMU',
      'PrusaToolChanger' => 'Tool changer', 'Puppies' => 'Internal boards', 'Modbus' => 'Internal boards',
      'Loadcell' => 'Nozzle load cell', 'Probe' => 'Bed probing', 'ModularBed' => 'Heated bed',
      'HTController' => 'Chamber heater', 'PowerPanic' => 'Power loss recovery', 'Touch' => 'Touchscreen',
      'GUI' => 'Screen', 'Buddy' => 'System', 'Core' => 'System', 'WDG' => 'System', 'EEPROM' => 'Saved settings',
      'Resources' => 'Firmware files', 'Bootloader' => 'Firmware update', 'EmergencyStop' => 'Emergency stop',
      'PhaseStepping' => 'Motor calibration', 'ToolOffsetCalib' => 'Tool calibration',
      'DockCalibration' => 'Tool calibration', 'Selftest' => 'Self-test', 'Metrics' => 'Telemetry',
      'OpenPrintTag' => 'Spool tags', 'NfcTask' => 'Spool tags', 'nfc' => 'Spool tags'
    }.freeze

    def self.call(...) = new(...).result
    def self.problem?(...) = %w[danger warning].include?(new(...).result.tone)

    def initialize(component:, text:, severity: nil)
      @component = component.to_s
      @text = text.to_s
      @severity = severity
    end

    def result
      rule, match = Rules.find(@component, @text)
      Result.new(area: area, meaning: rule && explain(rule, match), tone: rule&.tone || severity_tone)
    end

    private

    def explain(rule, match)
      format(rule.meaning, **match.named_captures(symbolize_names: true).transform_values(&:to_s))
    end

    def area
      return "Tool #{Regexp.last_match(1)}" if @component =~ /\ADwarf_(\d)\z/

      AREAS.fetch(@component) { @component.delete_prefix('-').presence }
    end

    def severity_tone
      return 'muted' if @severity.nil? || @severity > 4

      @severity == 4 ? 'warning' : 'danger'
    end
  end
end
