module PrinterSyslog
  # Picks the answers to StuckFilamentCheck's question out of the syslog stream. The question
  # makes the printer echo a one-time token just before it reports the detection state, so an
  # answer is the first state line from a printer that has just echoed a token. That ties it
  # to the right printer without relying on the sender's address, which Docker may rewrite.
  class ReplyMatcher
    Reply = Struct.new(:token, :state)

    STATES = {
      'Filament stuck detection on' => 'on',
      'Filament stuck detection off' => 'off',
      'Filament stuck detection not supported' => 'unsupported'
    }.freeze
    TOKEN = /\A#{StuckFilamentCheck::MARKER} (?<token>\h+)\z/
    TOKEN_TTL = 60.seconds
    MAX_PENDING = 200

    def initialize
      @pending = {}
    end

    # Returns a Reply when this message completes one, otherwise nil.
    def receive(message, source: nil, at: Time.current)
      key = [source, message.mac]
      if (match = TOKEN.match(message.text))
        remember(key, match[:token], at)
        return nil
      end

      state = STATES[message.text]
      token, seen_at = @pending.delete(key) if state
      Reply.new(token, state) if token && seen_at > at - TOKEN_TTL
    end

    private

    def remember(key, token, at)
      @pending.delete(key)
      @pending.shift if @pending.size >= MAX_PENDING
      @pending[key] = [token, at]
    end
  end
end
