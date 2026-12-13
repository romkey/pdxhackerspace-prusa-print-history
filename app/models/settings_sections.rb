# The areas of the settings pages that SettingsController shows at /settings/:section. Filament
# types and label printers have controllers of their own; SettingsHelper::SETTINGS_NAV lists
# all of them in nav order.
module SettingsSections
  ALL = %w[general kiosk retention training claims sign_in printers api prusa_connect home_assistant].freeze
  DEFAULT = 'general'.freeze
end
