# An admin's override of the automatic filament list for one printer: `allowed: true` lets the
# printer run the type even though it lacks what the type needs, `allowed: false` bans it
# even though the printer has everything. No rule means the automatic answer applies.
class PrinterFilamentRule < ApplicationRecord
  MODES = %w[auto allow ban].freeze

  belongs_to :printer, inverse_of: :filament_rules
  belongs_to :filament_type, inverse_of: :printer_rules

  validates :allowed, inclusion: { in: [true, false] }
  validates :filament_type_id, uniqueness: { scope: :printer_id }

  def mode
    allowed? ? 'allow' : 'ban'
  end
end
