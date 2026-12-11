require 'test_helper'

class PrinterFilamentRulesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @printer = printers(:prusa_mk4)
    @printer.update!(hardened_nozzle: false, ventilation: false)
  end

  test 'non-admins cannot override filament types' do
    login_as(users(:viewer))

    get printer_filament_rules_path(@printer)

    assert_response :forbidden

    patch printer_filament_rules_path(@printer), params: { rules: { filament_types(:pla).id => 'ban' } }

    assert_response :forbidden
    assert_empty @printer.filament_rules.reload
  end

  test 'admins allow and ban filament types on one printer' do
    login_as(users(:admin))
    abs = filament_types(:abs)
    pla = filament_types(:pla)

    get printer_filament_rules_path(@printer)

    assert_response :success
    assert_select "select[name=?] option[selected][value='auto']", "rules[#{abs.id}]"

    patch printer_filament_rules_path(@printer),
          params: { rules: { abs.id => 'allow', pla.id => 'ban', filament_types(:petg).id => 'auto', 0 => 'ban' } }

    assert_redirected_to printer_filament_rules_path(@printer)
    @printer.reload

    assert abs.allowed_on?(@printer)
    assert_not pla.allowed_on?(@printer)
    assert_equal 2, @printer.filament_rules.size

    get printer_filament_rules_path(@printer)

    assert_select "select[name=?] option[selected][value='allow']", "rules[#{abs.id}]"
    assert_select "select[name=?] option[selected][value='ban']", "rules[#{pla.id}]"

    get filament_types_path

    assert_select '#printer-filaments td', text: /1 allowed, 1 banned/
  end
end
