require 'test_helper'

module PrinterSyslog
  class RecorderTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    MAC = '10:9c:70:00:00:01'.freeze

    setup do
      @recorder = Recorder.new
      @printer = printers(:prusa_mk4)
    end

    def add(text, sequence: 1, uptime: 1_000_000, priority: 14, component: 'Marlin')
      line = %(<#{priority}>1 - #{MAC} buddy #{component} - [metrics@64164 v="5" msg="#{sequence}" tm="#{uptime}"] )
      @recorder.add(Message.parse(line + text), source: '10.0.0.5')
    end

    def recorded
      @recorder.flush
      PrinterSyslogMessage.order(:id).to_a
    end

    test 'stores a message with its printer' do
      @printer.update!(syslog_mac: MAC)
      add('Thermal Runaway', priority: 11)
      message = recorded.sole

      assert_equal @printer, message.printer
      assert_equal ['10.0.0.5', MAC, 3, 'Marlin', 'Thermal Runaway'],
                   message.values_at(:source_ip, :mac, :severity, :component, :text)
      assert_predicate message, :problem?
      assert_no_enqueued_jobs(only: PrinterSyslogIdentifyJob)
    end

    test 'an unknown sender is stored, looked up once, and attributed when learned' do
      add('one')
      recorded
      add('two', sequence: 2)

      assert_nil recorded.last.printer
      assert_enqueued_jobs(1, only: PrinterSyslogIdentifyJob)
      assert_equal([MAC, 2], PrinterSyslogMessage.unidentified_senders.sole.then { |s| [s.mac, s.count] })

      @printer.learn_syslog_mac!(MAC)

      assert_equal 2, @printer.syslog_messages.count
    end

    test 'notes missing messages and restarts, but not packets out of order' do
      add('a', sequence: 5, uptime: 50_000_000)
      add('b', sequence: 9, uptime: 51_000_000)
      add('late', sequence: 8, uptime: 50_900_000)
      add('c', sequence: 10, uptime: 52_000_000)
      add('booted', sequence: 0, uptime: 1_000_000)

      assert_equal [0, 3, 0, 0, 0], recorded.map(&:missed_before)
      assert_equal %w[booted], recorded.select(&:restarted?).map(&:text)
    end

    test 'stores what it cannot parse, including bytes the database rejects' do
      @recorder.add_raw("odd \x00\xFF data".b, source: '10.0.0.9')

      assert_equal ['10.0.0.9', nil, "odd \uFFFD data"], recorded.sole.values_at(:source_ip, :mac, :text)
    end

    test 'keeps messages while the database is away' do
      add('kept')
      PrinterSyslogMessage.stub(:insert_all!, ->(*) { raise ActiveRecord::ConnectionNotEstablished }) { @recorder.flush }

      assert_equal %w[kept], recorded.map(&:text)
    end

    test 'keeps messages from a printer deleted in the meantime' do
      @printer.update!(syslog_mac: MAC)
      add('before')
      recorded
      @printer.destroy!
      add('after', sequence: 2)

      assert_equal([['after', nil]], recorded.map { |m| [m.text, m.printer_id] })
    end

    test 'uses a sender as soon as it is assigned, and moved' do
      add('unknown')
      recorded
      @printer.learn_syslog_mac!(MAC)
      add('first', sequence: 2)
      recorded
      printers(:prusa_xl).learn_syslog_mac!(MAC)
      @printer.syslog_messages.delete_all
      add('second', sequence: 3)

      assert_equal printers(:prusa_xl), recorded.last.printer
    end

    test 'a printer deleted during a write costs no other printer its messages' do
      @printer.update!(syslog_mac: MAC)
      add('kept')
      @recorder.define_singleton_method(:senders) { { MAC => 0 } }

      assert_empty recorded

      @recorder.singleton_class.remove_method(:senders)

      assert_equal @printer, recorded.sole.printer
    end

    test 'the lookup matches a printer by address, only when exactly one fits' do
      @printer.update!(hostname: '10.0.0.5')
      printers(:prusa_xl).update!(hostname: '10.0.0.6')
      printers(:prusa_mini).update!(hostname: '10.0.0.7')
      PrinterSyslogIdentifyJob.perform_now(MAC, '10.0.0.5')

      assert_equal MAC, @printer.reload.syslog_mac

      Printer.where(printer_type: 'prusa').find_each { |p| p.update!(syslog_mac: nil, hostname: '10.0.0.5') }
      PrinterSyslogIdentifyJob.perform_now(MAC, '10.0.0.5')

      assert_not Printer.exists?(syslog_mac: MAC)
    end
  end
end
