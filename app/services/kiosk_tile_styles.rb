# How each kiosk tile looks in each state: background, text and accent colors, plus an
# optional animated effect. Admins tune them on Settings -> Kiosk; anything not set there
# falls back to DEFAULTS, which is the board's original look.
#
# The accent is the tile's border. A pulse swings the border between the background and the
# accent, a flash swaps the background and the accent, and a glow brightens the whole tile.
class KioskTileStyles
  # appearance => label. These are KioskPresenter's states, plus a finished print nobody
  # has claimed, which gets its own look.
  APPEARANCES = KioskPresenter::STATE_LABELS.dup.tap do |labels|
    labels['done-unclaimed'] = 'Print done, unclaimed'
  end.freeze

  EFFECTS = { 'flash' => 'Flash', 'pulse' => 'Pulse border', 'glow' => 'Glow' }.freeze
  # Seconds per cycle at each intensity; intensity 0 is no effect at all.
  DURATIONS = [nil, 4.0, 3.0, 2.5, 2.0, 1.6, 1.2, 1.0, 0.8, 0.6, 0.4].freeze
  MAX_INTENSITY = DURATIONS.size - 1
  COLOR_FIELDS = %w[background foreground accent].freeze
  HEX_COLOR = /\A#\h{6}\z/

  DEFAULTS = {
    'available' => { 'background' => '#15803d', 'foreground' => '#ffffff', 'accent' => '#15803d' },
    'busy' => { 'background' => '#f4f4f5', 'foreground' => '#09090b', 'accent' => '#f4f4f5' },
    'paused' => { 'background' => '#2563eb', 'foreground' => '#ffffff', 'accent' => '#2563eb' },
    'attention' => { 'background' => '#f97316', 'foreground' => '#09090b', 'accent' => '#ffffff',
                     'effect' => 'flash', 'intensity' => 8 },
    'error' => { 'background' => '#dc2626', 'foreground' => '#ffffff', 'accent' => '#ffffff',
                 'effect' => 'pulse', 'intensity' => 4 },
    'claim' => { 'background' => '#c026d3', 'foreground' => '#ffffff', 'accent' => '#ffffff',
                 'effect' => 'pulse', 'intensity' => 6 },
    'done' => { 'background' => '#0e7490', 'foreground' => '#ffffff', 'accent' => '#0e7490' },
    'done-unclaimed' => { 'background' => '#0e7490', 'foreground' => '#ffffff', 'accent' => '#0e7490',
                          'effect' => 'glow', 'intensity' => 2 },
    'offline' => { 'background' => '#27272a', 'foreground' => '#a1a1aa', 'accent' => '#3f3f46' },
    'out-of-service' => { 'background' => '#000000', 'foreground' => '#ffffff', 'accent' => '#ffffff' }
  }.transform_values { |style| { 'effect' => 'pulse', 'intensity' => 0 }.merge(style).freeze }.freeze

  Style = Struct.new(:key, :background, :foreground, :accent, :effect, :intensity, keyword_init: true) do
    def label
      KioskTileStyles::APPEARANCES.fetch(key)
    end

    def animated?
      intensity.positive?
    end

    def duration
      KioskTileStyles::DURATIONS[intensity]
    end

    # How much brighter a glow gets at its peak.
    def glow
      (1.1 + (0.125 * intensity)).round(3)
    end

    def css_variables
      vars = { '--tile-bg' => background, '--tile-fg' => foreground, '--tile-accent' => accent }
      vars['--tile-fx-duration'] = "#{duration}s" if animated?
      vars['--tile-glow'] = glow if animated? && effect == 'glow'
      vars.map { |name, value| "#{name}: #{value}" }.join('; ')
    end

    def css_class
      "kiosk-fx--#{effect}" if animated?
    end

    def to_h
      { 'background' => background, 'foreground' => foreground, 'accent' => accent,
        'effect' => effect, 'intensity' => intensity }
    end
  end

  # Every appearance's style, with saved choices laid over the defaults.
  def self.load
    new(Setting.kiosk_tile_styles)
  end

  # Only the known appearances and fields, and only well-formed values, survive.
  def self.sanitize(input)
    input = input.to_unsafe_h if input.respond_to?(:to_unsafe_h)
    return {} unless input.is_a?(Hash)

    input.to_h.slice(*APPEARANCES.keys).transform_values { |fields| sanitize_fields(fields) }.compact_blank
  end

  def self.sanitize_fields(fields)
    return {} unless fields.respond_to?(:to_h)

    fields = fields.to_h.stringify_keys
    clean = COLOR_FIELDS.index_with { |field| fields[field].to_s.downcase }.select { |_, v| v.match?(HEX_COLOR) }
    clean['effect'] = fields['effect'] if EFFECTS.key?(fields['effect'])
    intensity = Integer(fields['intensity'].to_s, exception: false)
    clean['intensity'] = intensity.clamp(0, MAX_INTENSITY) if intensity
    clean
  end

  private_class_method :sanitize_fields

  def initialize(saved = {})
    saved = self.class.sanitize(saved)
    @styles = DEFAULTS.to_h do |key, defaults|
      [key, Style.new(key: key, **defaults.merge(saved.fetch(key, {})).symbolize_keys)]
    end
  end

  def [](key)
    @styles.fetch(key)
  end

  def each(&)
    @styles.each_value(&)
  end
end
