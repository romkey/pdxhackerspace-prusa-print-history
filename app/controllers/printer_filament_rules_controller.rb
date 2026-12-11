# Per-printer overrides of the automatic filament list (PrinterFilamentRule): an admin picks,
# for each filament type, Automatic, Always allow or Ban.
class PrinterFilamentRulesController < ApplicationController
  layout 'settings'

  before_action :require_admin
  before_action :set_printer

  def edit
    @filament_types = FilamentType.ordered
  end

  def update
    type_ids = FilamentType.pluck(:id).map(&:to_s)
    modes = params.fetch(:rules, {}).permit(*type_ids).to_h
    @printer.apply_filament_rules!(modes.select { |_id, mode| PrinterFilamentRule::MODES.include?(mode) })
    redirect_to printer_filament_rules_path(@printer), notice: "Filament types for #{@printer.name} saved."
  end

  private

  def set_printer
    @printer = Printer.includes(:filament_rules).find(params.expect(:printer_id))
  end
end
