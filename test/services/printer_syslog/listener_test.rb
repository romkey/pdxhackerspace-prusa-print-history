require 'test_helper'

module PrinterSyslog
  class ListenerTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    setup { @listener = Listener.new }

    def line(text, mac: '10:9c:70:00:00:01', component: 'Marlin')
      %(<14>1 - #{mac} buddy #{component} - [metrics@64164 v="5" msg="7" tm="123456"] #{text}).b
    end

    def hear(text, source: '10.0.0.5', **)
      @listener.handle(line(text, **), source: source)
    end

    test 'an answer after an echoed token is handed to the reply job' do
      hear('filament-check a1b2c3d4e5f6')

      assert_enqueued_with(job: StuckFilamentReplyJob, args: ['a1b2c3d4e5f6', 'off', '10:9c:70:00:00:01']) do
        hear('Filament stuck detection off')
      end
    end

    test 'other lines in between are ignored' do
      hear('filament-check a1b2c3d4e5f6')
      hear('Marlin state changed', component: 'MarlinServer')

      assert_enqueued_with(job: StuckFilamentReplyJob, args: ['a1b2c3d4e5f6', 'on', '10:9c:70:00:00:01']) do
        hear('Filament stuck detection on')
      end
    end

    test 'answers from several printers are kept apart, even behind one address' do
      hear('filament-check aaaaaaaaaaaa', mac: '10:9c:70:00:00:01')
      hear('filament-check bbbbbbbbbbbb', mac: '10:9c:70:00:00:02')
      hear('Filament stuck detection on', mac: '10:9c:70:00:00:01')
      hear('Filament stuck detection off', mac: '10:9c:70:00:00:02')

      assert_enqueued_with(job: StuckFilamentReplyJob, args: ['aaaaaaaaaaaa', 'on', '10:9c:70:00:00:01'])
      assert_enqueued_with(job: StuckFilamentReplyJob, args: ['bbbbbbbbbbbb', 'off', '10:9c:70:00:00:02'])
    end

    test 'a state nobody asked for, or repeated, or long after the token, is ignored' do
      assert_no_enqueued_jobs { hear('Filament stuck detection off') }

      hear('filament-check a1b2c3d4e5f6')
      hear('Filament stuck detection on')

      assert_no_enqueued_jobs { hear('Filament stuck detection on') }

      hear('filament-check a1b2c3d4e5f6')
      travel 2.minutes

      assert_no_enqueued_jobs { hear('Filament stuck detection off') }
    end

    test 'telemetry metrics are not recorded' do
      assert_no_difference -> { PrinterSyslogMessage.count } do
        recorder = Recorder.new
        Listener.new(recorder: recorder).handle('<14>1 - 10:9c:70:00:00:01 buddy - - - msg=1,tm=5,v=4 temp v=1i 0')
        recorder.flush
      end
    end

    test 'garbage and a failing queue do not raise' do
      assert_nothing_raised do
        @listener.handle("\xFF\x00 not syslog".b)
        @listener.handle('')
        hear('filament-check a1b2c3d4e5f6')
        StuckFilamentReplyJob.stub(:perform_later, ->(*) { raise 'redis is down' }) do
          hear('Filament stuck detection off')
        end
      end
    end

    test 'receives over UDP' do
      server = UDPSocket.new
      server.bind('127.0.0.1', 0)
      client = UDPSocket.new
      ['filament-check a1b2c3d4e5f6', 'Filament stuck detection not supported'].each do |text|
        client.send(line(text), 0, '127.0.0.1', server.addr[1])
        @listener.receive_from(server)
      end

      assert_enqueued_with(job: StuckFilamentReplyJob, args: ['a1b2c3d4e5f6', 'unsupported', '10:9c:70:00:00:01'])
    ensure
      client&.close
      server&.close
    end
  end
end
