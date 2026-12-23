require 'test_helper'

class StuckFilamentCheckTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  FakePrusaLink = Struct.new(:state) do
    def status = state.is_a?(Exception) ? raise(state) : { 'printer' => { 'state' => state } }

    def upload_file(io, filename:, size:)
      uploads << [filename, io.read(size)]
    end

    def uploads = @uploads ||= []
  end

  class FakeConnect
    attr_reader :sent

    def initialize(error: nil)
      @error = error
      @sent = []
    end

    def send_gcode(uuid, gcode) # rubocop:disable Naming/PredicateMethod
      raise @error if @error

      @sent << [uuid, gcode]
      true
    end
  end

  setup do
    PrusaConnectCredential.create!(refresh_token: 'r')
    @printer = printers(:prusa_mk4)
    @printer.update!(prusalink_key: 'k', prusa_connect_uuid: 'uuid-1')
    @connect = FakeConnect.new
  end

  def ask(state = 'IDLE', connect: @connect)
    StuckFilamentCheck.new(@printer, client: FakePrusaLink.new(state), connect: connect).ask!
  rescue StuckFilamentCheck::NotPossible
    false
  end

  def end_active_jobs
    @printer.jobs.active.find_each { |job| job.update!(status: 'finished') }
  end

  def answer(token, reply, state: 'IDLE', connect: @connect)
    StuckFilamentCheck.answer!(token, reply, client: FakePrusaLink.new(state), connect: connect)
  end

  test 'asks a quiet printer, echoing a one-time token first' do
    %w[IDLE READY FINISHED STOPPED].each { |state| ask(state) }
    token = @printer.reload.stuck_filament_token

    assert_equal ['uuid-1', "M118 filament-check #{token}\nM591"], @connect.sent.last
    assert_equal 4, @connect.sent.uniq.size
  end

  test 'leaves a busy or unreachable printer alone' do
    ['PRINTING', 'PAUSED', 'BUSY', 'ATTENTION', 'ERROR', nil, PrinterConnection::Error.new('down')].each do |state|
      assert_not ask(state)
    end
    assert_empty @connect.sent
    assert_nil @printer.reload.stuck_filament_asked_at
  end

  test 'only Prusa printers set up in Connect can be checked' do
    assert StuckFilamentCheck.checkable?(@printer)
    assert_not StuckFilamentCheck.checkable?(printers(:bambu_p2s))
    @printer.prusa_connect_uuid = nil

    assert_not StuckFilamentCheck.checkable?(@printer)
  end

  test 'off is turned back on and logged' do
    ask
    assert_difference -> { @printer.service_entries.repairs.count }, 1 do
      answer(@printer.stuck_filament_token, 'off')
    end

    assert_equal ['uuid-1', 'M591 S1 P'], @connect.sent.last
    entry = @printer.service_entries.recent.first

    assert_predicate entry, :automatic?
    assert_equal StuckFilamentCheck::SUMMARY, entry.summary
    assert_equal 'off', @printer.reload.stuck_filament_detection
  end

  test 'on and unsupported are recorded and nothing is sent or logged' do
    %w[on unsupported].each do |state|
      ask
      assert_no_difference [-> { ServiceEntry.count }, -> { @connect.sent.size }] do
        answer(@printer.reload.stuck_filament_token, state)
      end
      assert_equal state, @printer.reload.stuck_filament_detection
    end
  end

  test 'an answer counts once, and not when unknown or late' do
    ask
    token = @printer.stuck_filament_token
    answer(token, 'off')

    assert_no_difference -> { ServiceEntry.count } do
      answer(token, 'off')
      answer('ffffffffffff', 'off')
      ask
      travel(11.minutes) { answer(@printer.reload.stuck_filament_token, 'off') }
    end
  end

  test 'nothing is logged when turning it on was not possible' do
    failing = FakeConnect.new(error: PrusaConnect::Error.new('refused'))
    assert_no_difference -> { ServiceEntry.count } do
      ask
      answer(@printer.stuck_filament_token, 'off', connect: failing)
      ask
      answer(@printer.reload.stuck_filament_token, 'off', state: 'PRINTING')
    end
  end

  test 'through PrusaLink it prints a file that asks and then turns detection on' do
    end_active_jobs
    link = FakePrusaLink.new('FINISHED')
    StuckFilamentCheck.new(@printer, client: link, connect: @connect).ask!(via: 'link')
    token = @printer.reload.stuck_filament_token

    assert_equal [['filament-check.gcode', "M118 filament-check #{token}\nM591\nM591 S1 P\n"]], link.uploads

    assert_difference -> { @printer.service_entries.repairs.count }, 1 do
      answer(token, 'off', state: 'PRINTING')
    end
    assert_empty @connect.sent
  end

  test 'PrusaLink works without Prusa Connect, but not out of service or while busy' do
    end_active_jobs
    @printer.update!(prusa_connect_uuid: nil)
    check = ->(state) { StuckFilamentCheck.new(@printer, client: FakePrusaLink.new(state)).ask!(via: 'link') }
    check.call('IDLE')

    assert_raises(StuckFilamentCheck::NotPossible) { check.call('PRINTING') }
    @printer.update!(out_of_service_since: Time.current)

    assert_raises(StuckFilamentCheck::NotPossible) { check.call('IDLE') }
  end

  test 'PrusaLink waits until the last print is recorded as ended' do
    link = FakePrusaLink.new('FINISHED')
    check = StuckFilamentCheck.new(@printer, client: link, connect: @connect)
    error = assert_raises(StuckFilamentCheck::NotPossible) { check.ask!(via: 'link') }

    assert_match(/still recording/, error.message)
    link.state = 'PRINTING'
    error = assert_raises(StuckFilamentCheck::NotPossible) { check.ask!(via: 'link') }

    assert_match(/is printing/, error.message)
    link.state = 'FINISHED'
    end_active_jobs
    check.ask!(via: 'link')

    assert_equal 1, link.uploads.size
  end

  test 'the answer teaches the app the syslog address, even one held by another printer' do
    other = printers(:prusa_xl)
    other.update!(syslog_mac: '10:9c:70:00:00:01')
    ask
    StuckFilamentCheck.answer!(@printer.stuck_filament_token, 'on', mac: '10:9c:70:00:00:01')

    assert_equal '10:9c:70:00:00:01', @printer.reload.syslog_mac
    assert_nil other.reload.syslog_mac
  end

  test 'a question that seems not to have been sent is noted, but its answer still counts' do
    assert_not ask(connect: FakeConnect.new(error: PrusaConnect::Error.new('timed out')))
    assert_predicate @printer.reload, :stuck_filament_unsent?

    assert_difference -> { @printer.service_entries.repairs.count }, 1 do
      answer(@printer.stuck_filament_token, 'off')
    end
    assert_equal ['uuid-1', 'M591 S1 P'], @connect.sent.last

    ask

    assert_not_predicate @printer.reload, :stuck_filament_unsent?
  end

  test 'a PrusaLink check that seemed to fail is still recognized when it runs' do
    end_active_jobs
    link = FakePrusaLink.new('IDLE')
    link.define_singleton_method(:upload_file) { |*, **| raise PrinterConnection::Error, 'timed out' }

    assert_raises(StuckFilamentCheck::NotPossible) do
      StuckFilamentCheck.new(@printer, client: link, connect: @connect).ask!(via: 'link')
    end
    assert StuckFilamentCheck.own_print?(@printer.reload, { 'id' => 7 })
  end

  test 'a slow failure does not mark a newer check as unsent' do
    printer = @printer
    connect = Object.new
    connect.define_singleton_method(:send_gcode) do |*|
      Printer.find(printer.id).update!(stuck_filament_token: 'newer', stuck_filament_unsent: false)
      raise PrusaConnect::Error, 'timed out'
    end

    assert_not ask(connect: connect)
    assert_equal ['newer', false], @printer.reload.values_at(:stuck_filament_token, :stuck_filament_unsent)
  end

  test 'an unnamed print is not taken for the check while a job is tracked' do
    end_active_jobs
    @printer.update!(stuck_filament_via: 'link', stuck_filament_asked_at: Time.current)

    assert StuckFilamentCheck.own_print?(@printer, { 'id' => 7 })
    @printer.jobs.first.update!(status: 'printing')

    assert_not StuckFilamentCheck.own_print?(@printer, { 'id' => 7 })
  end

  test 'recognizes its own print' do
    end_active_jobs
    named = ->(name) { { 'id' => 7, 'file' => { 'display_name' => name, 'name' => 'FILAME~1.GCO' } } }

    assert StuckFilamentCheck.own_print?(@printer, named.call('filament-check.gcode'))
    assert_not StuckFilamentCheck.own_print?(@printer, named.call('vase.gcode'))
    assert_not StuckFilamentCheck.own_print?(@printer, { 'id' => 7 })
    @printer.update!(stuck_filament_via: 'link', stuck_filament_asked_at: Time.current)

    assert StuckFilamentCheck.own_print?(@printer, { 'id' => 7 })
    assert_not StuckFilamentCheck.own_print?(@printer, nil)
  end

  test 'a print ending queues a check, progress does not' do
    job = @printer.jobs.create!(filename: 'a.gcode', status: 'printing', started_at: 1.hour.ago)

    assert_no_enqueued_jobs(only: StuckFilamentCheckJob) { job.update!(progress_percent: 50) }
    assert_enqueued_with(job: StuckFilamentCheckJob, args: [@printer.id]) { job.update!(status: 'finished') }
    assert_no_enqueued_jobs(only: StuckFilamentCheckJob) { job.update!(cleared_at: Time.current) }
  end

  test 'the hourly job checks only printers that can be checked' do
    assert_enqueued_jobs(1, only: StuckFilamentCheckJob) { FanOutStuckFilamentChecksJob.perform_now }
  end
end
