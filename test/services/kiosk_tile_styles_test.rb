require 'test_helper'

class KioskTileStylesTest < ActiveSupport::TestCase
  test 'every kiosk state has a default look' do
    styles = KioskTileStyles.new

    KioskPresenter::STATE_LABELS.each_key { |state| assert styles[state] }
    assert styles['done-unclaimed']
  end

  test 'the defaults are the original board: attention flashes, errors and claims pulse' do
    styles = KioskTileStyles.new

    assert_equal ['kiosk-fx--flash', 0.8], [styles['attention'].css_class, styles['attention'].duration]
    assert_equal ['kiosk-fx--pulse', 2.0], [styles['error'].css_class, styles['error'].duration]
    assert_equal ['kiosk-fx--pulse', 1.2], [styles['claim'].css_class, styles['claim'].duration]
    assert_equal ['kiosk-fx--glow', 3.0], [styles['done-unclaimed'].css_class, styles['done-unclaimed'].duration]
    assert_in_delta 1.35, styles['done-unclaimed'].glow
    assert_nil styles['available'].css_class
    assert_equal '--tile-bg: #000000; --tile-fg: #ffffff; --tile-accent: #ffffff',
                 styles['out-of-service'].css_variables
  end

  test 'intensity 0 turns the effect off' do
    style = KioskTileStyles.new('error' => { 'intensity' => 0 })['error']

    assert_not style.animated?
    assert_nil style.css_class
    assert_not_includes style.css_variables, '--tile-fx-duration'
  end

  test 'saved values lay over the defaults, and bad ones are dropped' do
    style = KioskTileStyles.new(
      'paused' => { 'background' => '#FF0000', 'foreground' => 'red', 'effect' => 'spin', 'intensity' => '99' },
      'bogus' => { 'background' => '#000000' }
    )['paused']

    assert_equal ['#ff0000', '#ffffff', 'pulse', KioskTileStyles::MAX_INTENSITY],
                 [style.background, style.foreground, style.effect, style.intensity]
  end

  test 'sanitize keeps only known appearances and fields' do
    clean = KioskTileStyles.sanitize('busy' => { 'accent' => '#00ff00', 'evil' => 'x' }, 'nope' => {}, 'error' => 'x')

    assert_equal({ 'busy' => { 'accent' => '#00ff00' } }, clean)
    assert_empty KioskTileStyles.sanitize('')
  end

  test 'loads saved choices from settings' do
    Setting.kiosk_tile_styles = { 'done' => { 'background' => '#222222' } }

    assert_equal '#222222', KioskTileStyles.load['done'].background
  end
end
