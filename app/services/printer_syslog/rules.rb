module PrinterSyslog
  # What the Buddy firmware's messages mean, taken from its source. A meaning can use the
  # pattern's named groups. tone overrides the one implied by the message's severity.
  module Rules # rubocop:disable Metrics/ModuleLength -- a table
    Rule = Data.define(:components, :pattern, :meaning, :tone)

    def self.rule(components, pattern, meaning, tone = nil)
      Rule.new(Array(components), pattern, meaning, tone)
    end
    private_class_method :rule

    STUCK_FILAMENT = [
      rule('Marlin', /\Afilament-check \h+\z/, 'This app asked for the stuck filament detection setting.', 'muted'),
      rule('Marlin', /\AFilament stuck detection on\z/, 'Stuck filament detection is on.', 'success'),
      rule('Marlin', /\AFilament stuck detection off\z/,
           'Stuck filament detection is off. Choosing Disable when the printer stops for stuck filament does this.',
           'warning'),
      rule('Marlin', /\AFilament stuck detection not supported\z/, "This model can't detect stuck filament.", 'muted'),
      rule('MarlinServer', /\AE-stall detection on permanent\z/,
           'Stuck filament detection was turned on and stays on.', 'success'),
      rule('MarlinServer', /\AE-stall detection off permanent\z/,
           'Stuck filament detection was turned off and stays off.', 'warning'),
      rule('MarlinServer', /\AE-stall detection (?<state>on|off) \(restore\)\z/,
           'Stuck filament detection went back to the saved setting: %<state>s.', 'muted'),
      rule('MarlinServer', /\AE-stall detection (?<state>on|off)\z/,
           'Stuck filament detection was turned %<state>s until the printer restarts.', 'muted'),
      rule('Marlin', /\AE-motor stall detected\z/, 'The extruder motor stalled: the filament may be stuck.', 'warning'),
      rule('MarlinServer', /\AE-stall detected but suppressed\z/,
           'The extruder motor stalled, but the print said to ignore it.', 'warning')
    ].freeze

    PRINTING = [
      rule('Marlin', /\Astart\z/, 'The printer started up.', 'muted'),
      rule('Marlin', /\AFile opened: (?<file>.+?) Size:\s*\d+/, 'Opened the print file %<file>s.'),
      rule('Marlin', /\ADone printing file\z/, 'The print finished.', 'success'),
      rule('MarlinServer', /\AExtUI: onPrintTimerStarted\z/, 'Printing started or continued.'),
      rule('MarlinServer', /\AExtUI: onPrintTimerPaused\z/, 'The print paused.'),
      rule('MarlinServer', /\AExtUI: onPrintTimerStopped\z/, 'The print ended.'),
      rule('MarlinServer', /\AParking (?:XY|Z)\z/, 'Moving the head out of the way.'),
      rule('MarlinServer', /\AG-Code Loader: Loading (?<file>.+)\z/, 'Running the G-code file %<file>s.'),
      rule('MarlinServer', /\AG-Code Loader: failed/, "The printer couldn't read a G-code file."),
      rule('MarlinServer', /\AGCodeInfo: (?:loading|loading finished)\z/, 'Reading the print file.'),
      rule('MarlinServer', /\AGCodeInfo: waiting for downloading more/,
           'Waiting for more of the print file to download.', 'muted'),
      rule('MarlinServer', /\AGCodeInfo: not valid: (?<reason>.+)\z/, "The print file isn't valid: %<reason>s."),
      rule('MarlinServer', /\AGCodeInfo: fail to/, "The printer couldn't open the print file."),
      rule('MarlinServer', /\AScheduled media retry|\ATry recover from media error/,
           'The printer lost access to the print file (USB drive or download) and is trying again.', 'warning'),
      rule('MarlinServer', /\Aset_warning\((?<number>\d+)\)\z/,
           'The printer showed a warning on its screen (number %<number>s).', 'warning'),
      rule('MarlinServer', /\APause::sideFS runout\z/, 'The filament ran out at the side sensor.', 'warning'),
      rule('MarlinServer', /\Afilament_change\(\) aborted/, "A filament change couldn't start.", 'warning'),
      rule('MarlinServer', /\AAbsorbing heat/, "Heat soak skipped: it wasn't needed."),
      rule('Marlin', /\ASpool join from (?<from>\d+) to (?<to>\d+)/,
           'A spool ran out and the print moved to another (tool index %<from>s to %<to>s).'),
      rule('Marlin', /\AUnknown command: "(?<command>.*)"/, "The print sent a command this printer doesn't know: " \
                                                            '%<command>s.'),
      rule('MediaPrefetch', /cropped|\ACropped/i, 'A line in the print file was too long and was cut short.'),
      rule('PRUSA_PACK_READER', /corrupted|cropped|Malformed|mismatch/i, 'The print file is damaged or incomplete.',
           'danger'),
      rule('Buddy', /\AMetadata in gcode not found\z/, 'The print file has no slicer information.', 'muted')
    ].freeze

    HARDWARE = [
      rule(%w[Marlin MarlinServer], /Thermal Runaway/i,
           'Emergency stop: a heater lost control of its temperature.', 'danger'),
      rule(%w[Marlin MarlinServer], /MAXTEMP/, 'Emergency stop: a temperature reading was too high.', 'danger'),
      rule(%w[Marlin MarlinServer], /MINTEMP/,
           'Emergency stop: a temperature reading was too low, often a loose or broken sensor.', 'danger'),
      rule(%w[Marlin MarlinServer], /Heating failed/i, "Emergency stop: a heater didn't warm up in time.", 'danger'),
      rule(%w[Marlin MarlinServer], /\APrinter killed: (?<reason>.+)\z/,
           'The printer shut itself down: %<reason>s.', 'danger'),
      rule('Marlin', /\APrinter halted\. kill\(\) called!|\ABSOD\z|\AFatal error/,
           'The printer stopped with a fatal error and needs a restart.', 'danger'),
      rule('Marlin', /\AThermal protection tripped/, 'A heater acted oddly; checking that the nozzle is in place.'),
      rule('Marlin', /cold extrusion prevented/, "Didn't push filament because the nozzle was too cold.", 'warning'),
      rule('Marlin', /\AUneven bed detected/, 'The bed is unusually uneven. Check for debris or run the calibration.'),
      rule('Marlin', /\ANozzle cleaner cleaning failed/, "The nozzle couldn't be cleaned, so the print can't go on."),
      rule('Marlin', /\AFINDA filament runout!\z/, 'The MMU ran out of filament.', 'warning'),
      rule('MarlinServer', /\A(?<fan>.+?) FAN RPM is not OK - Actual: (?<rpm>\d+)/,
           'The %<fan>s fan is not at the right speed (%<rpm>s rpm). Check for a blockage or a failing fan.', 'danger'),
      rule('PowerPanic', /\Apowerpanic triggered\z/, 'The power failed. Saving the print.', 'danger'),
      rule('PowerPanic', /\Apowerpanic (?:saving|complete)\z/, 'Saved the print during the power failure.', 'warning'),
      rule('PowerPanic', /\AFound panic data\z|\APower panic data valid\z/,
           'Found a print saved when the power failed.', 'warning'),
      rule('PowerPanic', /\Aresuming/, 'Continuing the print saved when the power failed.', 'warning'),
      rule('PowerPanic', /\Apowerpanic (?:prepared|reset)\z/, 'Ready to save the print if the power fails.', 'muted'),
      rule('PowerPanic', /\AFailed|\ALoad failed|CRC invalid/,
           "The print saved for a power failure can't be used."),
      rule('EmergencyStop', /\AEmergency (?:start|stop)\z|\AQuickstop\z/, 'Emergency stop: the printer halted its ' \
                                                                          'movement.', 'danger'),
      rule('EmergencyStop', /\AEmergency over\z/, 'The emergency stop is over.', 'muted'),
      rule('FSensor', /\AInjected runout for T: (?<tool>\d+)/, 'The filament ran out (tool index %<tool>s).',
           'warning'),
      rule('FSensor', /\AInjected autoload\z/, 'Filament was inserted; loading it.'),
      rule('FSensor', /\AValue .* (?:is within the safe zone|out of valid range)/,
           'The filament sensor reading is unreliable. Calibrate the sensor.'),
      rule('PrusaToolChanger', /triggering toolchanger recovery/,
           "A tool didn't dock or pick up properly. The printer is trying to recover."),
      rule('PrusaToolChanger', /\ADwarf #(?<tool>\d+) picked successfully\z/, 'Picked up tool %<tool>s.'),
      rule('PrusaToolChanger', /\ADwarf #(?<tool>\d+) parked successfully\z/, 'Parked tool %<tool>s.'),
      rule('PrusaToolChanger', /\A(?:Activated|Deactivated) Dwarf/, 'Switching tools.'),
      rule('Puppies', /\ACommunication error/, 'Lost contact with an internal board; restarting it.'),
      rule('Dwarf', /reset by its watchdog/, "A tool's board stopped responding and restarted."),
      rule('WDG', /\AWatchdog '(?<name>.+)' not kicked\z/, 'Part of the firmware froze (%<name>s); it will restart.'),
      rule('ModularBed', /\AFailed/, "The printer couldn't read from the heated bed."),
      rule('MMU2', /\ACooldown|\AHeater cooldown/i, 'The nozzle is cooling while the MMU waits for help.', 'warning'),
      rule('MMU2', /\ASaving and parking\z/, 'The print is waiting: the MMU needs help.', 'warning'),
      rule('MMU2', /\AFW version: (?<version>.+)\z/, 'MMU firmware is %<version>s.'),
      rule('Touch', /\ATouch error, disabling touch\z/, 'The touchscreen failed and was turned off. Use the knob.')
    ].freeze

    SYSTEM = [
      rule('Network', /\A(?<link>ESP|Eth) link went up\z/, 'Network connected.', 'muted'),
      rule('Network', /\A(?<link>ESP|Eth) link went down\z/, 'Network disconnected.', 'warning'),
      rule('Network', /\AStarting DHCP/, 'Getting a network address.'),
      rule('Network', /\ASetting static IP/, 'Using its fixed network address.'),
      rule('Network', /\AReconfigure\z/, 'Applying network settings.'),
      rule('Network', /\AESP not responsive/, 'The Wi-Fi module stopped responding; restarting it.'),
      rule(%w[Network ESPIF], /dropping packet/, 'The printer was too busy to handle some network traffic.'),
      rule('ESPIF', /\AJoining AP (?<name>.*):\*\(\d+\)\z/, 'Joining the Wi-Fi network %<name>s.'),
      rule('ESPIF', /\AClient config complete/, 'Joined Wi-Fi.'),
      rule('ESPIF', /\AReset ESP\z/, 'Restarting the Wi-Fi module.'),
      rule('ESPIF', /\AFirmware version mismatch/, 'The Wi-Fi module needs a firmware update.'),
      rule('Ping', /./, 'Checking the network connection.', 'muted'),
      rule('socket', /\ADNS resolution failed on host: (?<host>.+)\z/, "Couldn't look up %<host>s. Check DNS and the " \
                                                                       'internet connection.', 'warning'),
      rule('socket', /\Alwip (?:recv|send) failed/, 'A network connection dropped.', 'warning'),
      rule('connect', /\ACreating of connection failed|\Assl|\ASSL|\ALost connection|\AFailed with/,
           'Trouble reaching Prusa Connect.', 'warning'),
      rule('connect', /\AClose from server\z/, 'Prusa Connect closed the connection; the printer will reconnect.'),
      rule('connect', /\ADownload done, result (?<result>\d+)\z/, 'A download from Prusa Connect ended.'),
      rule('connect', /\ANo transfer to recover\z/, 'No interrupted download to continue.'),
      rule('connect', /\ARecovering transfer (?<file>.+)\z/, 'Continuing the interrupted download of %<file>s.'),
      rule('transfers', /\AHTTP (?<status>\d+)\z/, 'A download was refused (HTTP %<status>s).'),
      rule('transfers', /\ATCP err|\Aremote close/, 'The connection dropped during a file transfer.', 'warning'),
      rule('transfers', /fwrite|fflush|Failed to write|write failed|sync fail/,
           "Couldn't save a file. The USB drive may be full, failing or unplugged."),
      rule('FileSystem', /bad block/, 'Part of the internal storage is worn out.'),
      rule('Resources', /\AFailed|failed|Malformed|does not match/, "The printer's firmware files are damaged. " \
                                                                    'Reinstall the firmware.'),
      rule('Marlin', /\AVersion: (?<version>.+)\z/, 'Firmware version %<version>s.'),
      rule('Marlin', /\ASyslog configured successfully\z/, 'Syslog settings were changed.')
    ].freeze

    BY_COMPONENT = [*STUCK_FILAMENT, *PRINTING, *HARDWARE, *SYSTEM].each_with_object({}) do |rule, index|
      rule.components.each { |component| (index[component] ||= []) << rule }
    end.freeze

    # The first matching rule and its MatchData, or nil.
    def self.find(component, text)
      # The boards of a multi-tool printer log as Dwarf_1, Dwarf_2 and so on.
      BY_COMPONENT.fetch(component.sub(/\ADwarf_\d\z/, 'Dwarf'), []).each do |rule|
        match = rule.pattern.match(text)
        return [rule, match] if match
      end
      nil
    end
  end
end
