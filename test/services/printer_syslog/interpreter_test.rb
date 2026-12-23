require 'test_helper'

module PrinterSyslog
  class InterpreterTest < ActiveSupport::TestCase
    def interpret(component, text, severity = 6)
      Interpreter.call(component: component, text: text, severity: severity)
    end

    test 'explains known messages, filling in details' do
      result = interpret('MarlinServer', 'Print FAN RPM is not OK - Actual: 120 rpm, PWM: 255', 3)

      assert_equal 'Print control', result.area
      assert_match(/\AThe Print fan is not at the right speed \(120 rpm\)/, result.meaning)
      assert_equal 'Opened the print file /usb/VASE~1.GCO.',
                   interpret('Marlin', 'File opened: /usb/VASE~1.GCO Size:12345').meaning
    end

    test 'flags serious events the firmware logs as information' do
      assert Interpreter.problem?(component: 'PowerPanic', text: 'powerpanic triggered', severity: 6)
      assert Interpreter.problem?(component: 'Marlin', text: 'E-motor stall detected', severity: 6)
      assert_not Interpreter.problem?(component: 'MarlinServer', text: 'GCodeInfo: waiting for downloading more...',
                                      severity: 3)
    end

    test 'falls back to the severity and the part of the printer' do
      assert_equal Interpreter::Result.new(area: 'Tool 2', meaning: nil, tone: 'danger'),
                   interpret('Dwarf_2', 'something new', 3)
      assert_equal(%w[Brand_new muted], interpret('Brand_new', '100% new').then { |r| [r.area, r.tone] })
      assert_nil interpret(nil, 'raw', nil).area
    end

    test 'every meaning can be filled in from its pattern' do
      Rules::BY_COMPONENT.values.flatten.uniq.each do |rule|
        names = rule.pattern.names.to_h { |name| [name.to_sym, 'x'] }

        assert_predicate format(rule.meaning, **names), :present?
        assert_includes [nil, 'muted', 'success', 'warning', 'danger'], rule.tone
      end
    end
  end
end
