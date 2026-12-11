module FilamentTypesHelper
  # Every filament type, loaded once per request (the dashboard asks for each printer).
  def all_filament_types
    @all_filament_types ||= FilamentType.ordered.to_a
  end

  def allowed_filament_types(printer)
    all_filament_types.select { |type| type.allowed_on?(printer) }
  end

  def filament_type_title(type)
    needs = []
    needs << 'hardened nozzle' if type.requires_hardened_nozzle?
    needs << 'ventilation' if type.requires_ventilation?
    title = "Nozzle #{type.nozzle_range_label}, bed #{type.bed_range_label}"
    title = "#{title}; needs #{needs.to_sentence}" if needs.any?
    title = "#{title}; requires #{type.required_training.to_sentence} training" if type.required_training.any?
    title
  end

  # "2 allowed, 1 banned" for a printer's PrinterFilamentRules, or "None".
  def filament_rules_summary(rules)
    allowed, banned = rules.partition(&:allowed?)
    parts = []
    parts << "#{allowed.size} allowed" if allowed.any?
    parts << "#{banned.size} banned" if banned.any?
    parts.any? ? parts.join(', ') : 'None'
  end

  def printer_capabilities_label(printer)
    parts = []
    parts << 'hardened nozzle' if printer.hardened_nozzle?
    parts << 'ventilation' if printer.ventilation?
    parts.any? ? parts.to_sentence.upcase_first : nil
  end
end
