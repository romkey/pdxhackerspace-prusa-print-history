require 'test_helper'

class FilamentCheckTest < ActiveSupport::TestCase
  setup do
    @job = jobs(:active_xl)
    @printer = @job.printer
    @printer.update!(hardened_nozzle: false, ventilation: false)
  end

  test 'a print whose filaments the printer can run has no problem' do
    assert_nil FilamentCheck.problem(@job)
  end

  test 'a filament banned on the printer is a problem even though the printer could run it' do
    @printer.apply_filament_rules!(filament_types(:petg).id.to_s => 'ban')

    assert_equal 'PETG is banned on this printer.', FilamentCheck.problem(@job.reload)
  end

  test 'a filament allowed on the printer is not a problem even though the printer lacks what it needs' do
    @job.tools.first.update!(material: 'ABS')

    assert_equal 'ABS needs ventilation.', FilamentCheck.problem(@job.reload)

    @printer.apply_filament_rules!(filament_types(:abs).id.to_s => 'allow')

    assert_nil FilamentCheck.problem(@job.reload)
  end
end
