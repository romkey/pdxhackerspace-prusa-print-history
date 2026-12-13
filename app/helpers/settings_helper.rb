# The settings side nav. Each entry is one settings area: a section of SettingsController
# (shown at /settings/:section) or a page of its own (filament types, label printers).
module SettingsHelper
  SettingsNavItem = Data.define(:key, :label, :icon, :controllers)

  SETTINGS_NAV = {
    'General' => [
      SettingsNavItem.new('general', 'Dashboard and footer', 'layout-text-window', []),
      SettingsNavItem.new('kiosk', 'Kiosk', 'display', []),
      SettingsNavItem.new('retention', 'Data retention', 'archive', [])
    ],
    'Members' => [
      SettingsNavItem.new('training', 'Training', 'mortarboard', []),
      SettingsNavItem.new('claims', 'Claim enforcement', 'hand-index', []),
      SettingsNavItem.new('sign_in', 'Sign-in links and kiosks', 'qr-code', [])
    ],
    'Printers' => [
      SettingsNavItem.new('printers', 'Printers', 'printer', []),
      SettingsNavItem.new('filament_types', 'Filament types', 'palette', %w[filament_types printer_filament_rules]),
      SettingsNavItem.new('label_printers', 'Label printers', 'tag', %w[label_printers])
    ],
    'Integrations' => [
      SettingsNavItem.new('api', 'API and tokens', 'code-slash', []),
      SettingsNavItem.new('prusa_connect', 'Prusa Connect', 'cloud', []),
      SettingsNavItem.new('home_assistant', 'Home Assistant', 'house', [])
    ]
  }.freeze

  def settings_nav_path(item)
    case item.key
    when 'filament_types' then filament_types_path
    when 'label_printers' then label_printers_path
    else settings_section_path(item.key)
    end
  end

  def settings_nav_active?(item)
    return item.controllers.include?(controller_name) if item.controllers.any?

    controller_name == 'settings' && params[:section] == item.key
  end
end
