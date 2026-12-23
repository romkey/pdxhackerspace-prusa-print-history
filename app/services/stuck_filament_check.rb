# Keeps stuck filament detection turned on. #ask! sends the printer G-code that asks for the
# setting; the answer comes back over syslog (PrinterSyslog::Listener) to .answer!, which
# turns detection back on when it is off and records that in the service log.
#
# The G-code normally goes through Prusa Connect. PrusaLink can only run G-code by printing a
# file, which replaces the finished print on the printer's screen and moves the head, so that
# way is only used when an admin asks for it. Its file asks first and then turns detection on
# regardless, to avoid a second "print" just for that.
class StuckFilamentCheck
  # Why a printer couldn't be asked, worded for an admin.
  class NotPossible < StandardError; end

  MARKER = 'filament-check'.freeze
  LINK_FILENAME = 'filament-check.gcode'.freeze
  ENABLE_GCODE = 'M591 S1 P'.freeze # P stores it, so it survives a restart
  QUIET_STATES = %w[IDLE READY FINISHED STOPPED].freeze
  STATES = %w[on off unsupported].freeze
  VIAS = %w[connect link].freeze
  ANSWER_WINDOW = 10.minutes
  SUMMARY = 'Stuck filament detection was off; turned it back on'.freeze
  DETAILS = "The printer reported stuck filament detection as off, so the app sent #{ENABLE_GCODE} to turn it on " \
            'permanently. Logged automatically.'.freeze

  # Can be checked through Prusa Connect, and so automatically.
  def self.checkable?(printer)
    linkable?(printer) && printer.prusa_connect_api?
  end

  # Can be checked through PrusaLink.
  def self.linkable?(printer)
    !printer.bambu? && printer.prusalink?
  end

  # Whether what the printer is running is our own PrusaLink check rather than a print.
  # Right after the start it may not name the file yet. Then it's taken for the check if one was
  # just asked for, unless a job is being tracked: that is a real print, and must not be ended.
  def self.own_print?(printer, job_payload)
    return false if job_payload.blank?

    file = job_payload['file'] || {}
    names = [file['display_name'], file['name']].compact_blank
    return names.include?(LINK_FILENAME) if names.any?

    printer.stuck_filament_via == 'link' && printer.stuck_filament_asked_at&.after?(2.minutes.ago) == true &&
      printer.jobs.active.none?
  end

  # Applies the answer to whichever printer was asked with this token. Unknown, repeated and
  # late answers are ignored. Only that printer knew the token, so mac is its syslog address.
  def self.answer!(token, state, mac: nil, **)
    return if token.blank? || STATES.exclude?(state)

    printer = Printer.find_by(stuck_filament_token: token)
    return if printer.nil?

    printer.learn_syslog_mac!(mac)
    new(printer, **).answer!(token, state)
  end

  def initialize(printer, client: nil, connect: nil)
    @printer = printer
    @client = client || printer.connection_client
    @connect = connect || PrusaConnect::ApiClient.new
  end

  def ask!(via: 'connect')
    refuse_unless_possible!(via)
    refuse_unless_quiet!
    refuse_unless_recorded! if via == 'link'

    token = SecureRandom.hex(6)
    # Saved first: the answer can arrive before the response does.
    @printer.update!(stuck_filament_token: token, stuck_filament_asked_at: Time.current, stuck_filament_via: via,
                     stuck_filament_unsent: false)
    send_question(token, via)
  rescue NotPossible
    # Only noted, not undone: after a timeout the printer may have the question all the same,
    # and then its answer, and the print a PrusaLink check runs as, must still be recognized.
    note_unsent(token) if token
    raise
  end

  def answer!(token, state)
    return unless accept_answer(token, state) && state == 'off'

    unless @printer.stuck_filament_via == 'link'
      refuse_unless_quiet!
      send_gcode(ENABLE_GCODE)
    end
    PrinterServiceLog.log_automatic_repair!(printer: @printer, summary: SUMMARY, details: DETAILS)
  rescue NotPossible => e
    Rails.logger.warn("[StuckFilamentCheck] detection is off, and could not be turned on: #{e.message}")
  end

  private

  def refuse_unless_possible!(via)
    return refuse_unless_printable! if via == 'link'
    return if self.class.checkable?(@printer)

    raise NotPossible, "#{@printer.name} isn't set up for Prusa Connect."
  end

  def refuse_unless_printable!
    raise NotPossible, "#{@printer.name} has no PrusaLink key configured." unless self.class.linkable?(@printer)
    raise NotPossible, "#{@printer.name} is out of service." if @printer.out_of_service?
  end

  # A job stays open for up to a minute after its print ends. Until then .own_print? couldn't
  # tell our print from that job's.
  def refuse_unless_recorded!
    return if @printer.jobs.active.none?

    raise NotPossible, "The app is still recording #{@printer.name}'s last print. Try again in a minute."
  end

  # Asks the printer itself, since our record can be a minute old. A print can still start
  # before the G-code arrives. That's harmless: M591 only waits for the moves already queued.
  def refuse_unless_quiet!
    state = @client.status&.dig('printer', 'state').to_s
    return if QUIET_STATES.include?(state.upcase)

    raise NotPossible, "#{@printer.name} is #{state.downcase.presence || 'in an unknown state'}."
  rescue PrinterConnection::Error => e
    raise NotPossible, "#{@printer.name} didn't respond: #{e.message}"
  end

  def send_question(token, via)
    question = "M118 #{MARKER} #{token}\nM591"
    via == 'link' ? print_gcode("#{question}\n#{ENABLE_GCODE}\n") : send_gcode(question)
  end

  # Unless a newer check has replaced this one, or the answer came anyway.
  def note_unsent(token)
    @printer.with_lock do
      @printer.update!(stuck_filament_unsent: true) if @printer.stuck_filament_token == token
    end
  end

  # Locked, so a duplicated UDP packet can't be acted on twice.
  def accept_answer(token, state)
    @printer.with_lock do
      next false unless @printer.stuck_filament_token == token

      in_time = @printer.stuck_filament_asked_at > ANSWER_WINDOW.ago
      answer = in_time ? { stuck_filament_detection: state, stuck_filament_answered_at: Time.current } : {}
      @printer.update!(stuck_filament_token: nil, **answer)
      in_time
    end
  end

  def send_gcode(gcode)
    @connect.send_gcode(@printer.prusa_connect_uuid, gcode)
  rescue PrusaConnect::Error => e
    raise NotPossible, "Prusa Connect didn't send the check to #{@printer.name}: #{e.message}"
  end

  def print_gcode(gcode)
    @client.upload_file(StringIO.new(gcode), filename: LINK_FILENAME, size: gcode.bytesize)
  rescue PrinterConnection::Error => e
    raise NotPossible, "PrusaLink didn't start the check on #{@printer.name}: #{e.message}"
  end
end
