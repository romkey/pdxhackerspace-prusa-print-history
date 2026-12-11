# The training a member needs to claim a print: what its printer requires, plus what each
# filament type its materials match requires (FilamentType#required_training). A material
# that matches no known type adds nothing.
class JobTraining
  def initialize(job, types: nil)
    @job = job
    @types = types
  end

  # Every topic the claimant needs, printer first.
  def topics
    TrainingTopics.normalize(printer_topics + filament_types.flat_map(&:required_training))
  end

  def printer_topics
    @job.printer.required_training
  end

  # The print's filament types that require training.
  def filament_types
    @filament_types ||= matched_types.select { |type| type.required_training.any? }
  end

  private

  def matched_types
    materials = @job.tools.filter_map { |tool| tool.material.presence }.uniq
    return [] if materials.empty?

    types = @types || FilamentType.ordered.to_a
    materials.filter_map { |material| FilamentType.match(material, types) }.uniq
  end
end
