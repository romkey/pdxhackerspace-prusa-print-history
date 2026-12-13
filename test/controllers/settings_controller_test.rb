require 'test_helper'

class SettingsControllerTest < ActionDispatch::IntegrationTest
  test 'anonymous users are redirected to login' do
    get settings_path

    assert_redirected_to login_path
  end

  test 'non-admin users get 403' do
    login_as(users(:viewer))
    get settings_path

    assert_response :forbidden
  end

  test 'settings opens on the first section' do
    login_as(users(:admin))
    get settings_path

    assert_redirected_to settings_section_path('general')
  end

  test 'admins can view every settings section, each with the side nav' do
    login_as(users(:admin))

    SettingsSections::ALL.each do |section|
      get settings_section_path(section)

      assert_response :success, section
      assert_select 'nav.settings-nav a.nav-link.active', 1
      assert_select 'nav.settings-nav a[href=?]', filament_types_path
    end
  end

  test 'the training section holds the Prusa training notice' do
    login_as(users(:admin))
    get settings_section_path('training')

    assert_select 'textarea[name="settings[prusa_untrained_message]"]'
    assert_select 'textarea[name="settings[prusa_trained_account_message]"]'
  end

  test 'the training section lists what each printer and filament type requires' do
    printers(:prusa_xl).update!(required_training: %w[Prusa])
    filament_types(:pa_cf).update!(required_training: ['Carbon fiber'])
    login_as(users(:admin))

    get settings_section_path('training')

    assert_select '#training-requirements td', text: /Carbon fiber/
    assert_select '#training-requirements td a', text: 'PA-CF'
    assert_select '#training-requirements td a', text: printers(:prusa_xl).name
    assert_select '#training-requirements .badge', text: 'Not listed'
  end

  test 'unknown sections are not found' do
    login_as(users(:admin))

    assert_raises(ActionController::RoutingError) { Rails.application.routes.recognize_path('/settings/nope') }
  end

  test 'saving a section returns to it' do
    login_as(users(:admin))
    patch settings_section_path('retention'), params: { settings: { image_retention_months: '6' } }

    assert_redirected_to settings_section_path('retention')
    assert_equal 6, Setting.image_retention_months
  end

  test 'admins can update settings' do
    login_as(users(:admin))
    patch settings_path, params: {
      settings: {
        default_ambient_sensor: 'sensor.new_ambient',
        dashboard_heading: 'PDX Hackerspace 3D Printers',
        footer_text: 'PDX Hackerspace 3D Printing',
        footer_link_label: 'FAQ',
        footer_link_url: 'https://example.com/faq',
        prusa_untrained_message: 'Do not print without training.',
        prusa_trained_account_message: 'Ask for Prusa on your account.'
      }
    }

    assert_redirected_to settings_section_path('general')
    assert_equal 'sensor.new_ambient', Setting.default_ambient_sensor
    assert_equal 'PDX Hackerspace 3D Printers', Setting.dashboard_heading
    assert_equal 'PDX Hackerspace 3D Printing', Setting.footer_text
    assert_equal 'FAQ', Setting.footer_link_label
    assert_equal 'https://example.com/faq', Setting.footer_link_url
    assert_equal 'Do not print without training.', Setting.prusa_untrained_message
    assert_equal 'Ask for Prusa on your account.', Setting.prusa_trained_account_message
  end

  test 'admins can update the API settings without touching the others' do
    Setting.dashboard_heading = 'Keep me'
    login_as(users(:admin))

    patch settings_path, params: {
      settings: {
        api_enabled: '1', api_members_can_create_tokens: '0', members_can_undo_clear: '0',
        api_member_max_access_level: 'read', api_member_token_default_days: '30',
        api_member_token_max_days: '', api_token_max_login_age_days: '14'
      }
    }

    assert_redirected_to settings_section_path('general')
    assert Setting.api_enabled?
    assert_not Setting.api_members_can_create_tokens?
    assert_not Setting.members_can_undo_clear?
    assert_equal 'read', Setting.api_member_max_access_level
    assert_equal 30, Setting.api_member_token_default_days
    assert_nil Setting.api_member_token_max_days
    assert_equal 14, Setting.api_token_max_login_age_days
    assert_equal 'Keep me', Setting.dashboard_heading
  end

  test 'admins can update sign-in link and kiosk settings' do
    login_as(users(:admin))

    patch settings_path, params: {
      settings: { api_kiosk_session_minutes: '5', login_link_ttl_minutes: '30', login_links_allow_admins: '1' }
    }

    assert_equal 5, Setting.api_kiosk_session_minutes
    assert_equal 30, Setting.login_link_ttl_minutes
    assert Setting.login_links_allow_admins?
  end

  test 'the API section has the API settings' do
    login_as(users(:admin))

    get settings_section_path('api')

    assert_select '#api input[name=?]', 'settings[api_enabled]'
  end

  test 'sign-in links and kiosks have their own section' do
    login_as(users(:admin))

    get settings_section_path('sign_in')

    assert_select 'input[name=?]', 'settings[login_links_enabled]'
    assert_select 'input[name=?]', 'settings[api_kiosk_session_minutes]'
  end

  test 'non-admins cannot update settings' do
    login_as(users(:viewer))
    patch settings_path, params: { settings: { default_ambient_sensor: 'sensor.nope' } }

    assert_response :forbidden
  end

  test 'admins can turn on claim enforcement and set its webhook' do
    login_as(users(:admin))

    assert_not Setting.enforce_claims?

    patch settings_path, params: {
      settings: { enforce_claims: '1', enforce_claims_webhook_url: ' https://hooks.example.com/claims ' }
    }

    assert Setting.enforce_claims?
    assert_equal 'https://hooks.example.com/claims', Setting.enforce_claims_webhook_url

    get settings_section_path('claims')

    assert_select '#enforcement input[name=?][checked]', 'settings[enforce_claims]'
  end

  test 'admins can set how many claim pauses come before cancelling' do
    login_as(users(:admin))

    patch settings_path, params: { settings: { claim_hold_max_pauses: '4' } }

    assert_equal 4, Setting.claim_hold_max_pauses

    get settings_section_path('claims')

    assert_select '#enforcement input[name=?][value=?]', 'settings[claim_hold_max_pauses]', '4'
  end

  test 'admins can turn on filament type enforcement' do
    login_as(users(:admin))

    assert_not Setting.enforce_filament_types?

    patch settings_section_path('claims'), params: { return_to: 'filament_types',
                                                     settings: { enforce_filament_types: '1' } }

    assert_redirected_to filament_types_path
    assert Setting.enforce_filament_types?
  end

  test 'admins can set the training topics' do
    login_as(users(:admin))

    assert_equal %w[Prusa], Setting.training_topics

    patch settings_path, params: { settings: { training_topics: "Prusa\n bambu \n\nPRUSA\nLaser" } }

    assert_equal %w[Prusa bambu Laser], Setting.training_topics

    patch settings_path, params: { settings: { training_topics: '' } }

    assert_empty Setting.training_topics
  end

  test 'admins can set and reset kiosk tile colors and effects' do
    login_as(users(:admin))
    get settings_section_path('kiosk')

    assert_select 'input[type=color][name=?][value=?]', 'settings[kiosk_tile_styles][attention][background]', '#f97316'
    assert_select 'input[type=range][name=?][value=?]', 'settings[kiosk_tile_styles][error][intensity]', '4'

    patch settings_section_path('kiosk'), params: {
      settings: { kiosk_tile_styles: { busy: { background: '#ABCDEF', foreground: '#000000', accent: 'nope',
                                               effect: 'glow', intensity: '3' } } }
    }

    assert_redirected_to settings_section_path('kiosk')
    busy = KioskTileStyles.load['busy']

    assert_equal ['#abcdef', '#000000', '#f4f4f5', 'glow', 3],
                 [busy.background, busy.foreground, busy.accent, busy.effect, busy.intensity]

    patch settings_section_path('kiosk'), params: { settings: { kiosk_tile_styles: '' } }

    assert_equal KioskTileStyles::DEFAULTS['busy'], KioskTileStyles.load['busy'].to_h
  end

  test 'admins can set the clearing instructions' do
    login_as(users(:admin))

    patch settings_section_path('kiosk'), params: { settings: { clear_instructions: "  Shelf by the door.\n" } }

    assert_equal 'Shelf by the door.', Setting.clear_instructions
    get settings_section_path('kiosk')

    assert_select 'textarea[name=?]', 'settings[clear_instructions]', text: 'Shelf by the door.'
  end

  test 'admins can set the screensaver timing' do
    login_as(users(:admin))
    get settings_section_path('kiosk')

    assert_select 'input[type=number][name=?][value=?]', 'settings[screensaver_delay_minutes]', '1'

    patch settings_section_path('kiosk'), params: {
      settings: { screensaver_delay_minutes: '15', screensaver_duration_minutes: '3', screensaver_gap_minutes: '20' }
    }

    minutes = %i[delay duration gap].map { |name| Setting.public_send(:"screensaver_#{name}_minutes") }

    assert_equal [15, 3, 20], minutes
  end

  test 'the kiosk page says what is holding the screensaver up' do
    login_as(users(:admin))

    get settings_section_path('kiosk')

    assert_select '#screensaver_status', text: /Not running now/ do
      assert_select 'li', text: 'No images uploaded yet.'
      assert_select 'li', text: /#{printers(:prusa_xl).name}: printing/
    end
  end
end
