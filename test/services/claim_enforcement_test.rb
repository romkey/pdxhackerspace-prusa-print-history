require 'test_helper'

class ClaimEnforcementTest < ActiveJob::TestCase
  class FakeClient
    attr_reader :calls
    attr_accessor :state

    def initialize(state)
      @state = state
      @calls = []
    end

    def job = { 'id' => 5, 'state' => @state }
    def status = { 'printer' => { 'state' => @state } }
    def pause_job(id) = @calls << [:pause, id]
    def resume_job(id) = @calls << [:resume, id]
  end

  setup do
    @printer = printers(:prusa_xl)
    @printer.update!(prusalink_key: 'k')
    @job = jobs(:active_xl)
    @job.update!(owner: nil)
    Setting.enforce_claims = true
  end

  test 'continues a held print once claimed and notifies the webhook' do
    @job.update!(status: 'paused', claim_hold_at: 1.minute.ago, owner: users(:viewer))
    client = FakeClient.new('PAUSED')

    assert_enqueued_with(job: ClaimEnforcementWebhookJob, args: [@job.id, 'continued', ['claimed']]) do
      assert ClaimEnforcement.release!(@job, client:)
    end

    assert_equal [[:resume, 5]], client.calls
    assert_not @job.reload.claim_held?
    event = @job.events.recent.first

    assert_equal %w[resumed claim_continued paused printing],
                 [event.event_type, event.reason, event.from_status, event.to_status]
  end

  test 'continues a claimed bambu print the printer reports as attention' do
    printer = printers(:bambu_p2s)
    @job.update!(printer:, status: 'attention', claim_hold_at: 1.minute.ago, owner: users(:viewer))
    client = FakeClient.new('ATTENTION')

    assert ClaimEnforcement.release!(@job, client:)
    assert_equal [[:resume, 5]], client.calls
    assert_not @job.reload.claim_held?
  end

  test 'continues a claimed bambu print the app paused for a claim even if its hold flag is missing' do
    printer = printers(:bambu_p2s)
    @job.update!(printer:, status: 'attention', claim_hold_at: nil, claim_pause_count: 2, owner: users(:viewer))
    client = FakeClient.new('ATTENTION')

    assert ClaimEnforcement.release!(@job, client:)
    assert_equal [[:resume, 5]], client.calls
  end

  test 'continues a claimed print stopped on a claim-enforcing printer with no hold recorded' do
    @job.update!(status: 'paused', claim_hold_at: nil, claim_pause_count: 0, owner: users(:viewer))
    client = FakeClient.new('PAUSED')

    assert ClaimEnforcement.release!(@job, client:)
    assert_equal [[:resume, 5]], client.calls
  end

  test 'does not resume a stopped print when claims are not enforced and it was never held' do
    Setting.enforce_claims = false
    @job.update!(status: 'attention', claim_hold_at: nil, claim_pause_count: 0, owner: users(:viewer))
    client = FakeClient.new('ATTENTION')

    assert_not ClaimEnforcement.release!(@job, client:)
    assert_empty client.calls
  end

  test 'drops the hold without resuming when the print is no longer paused' do
    @job.update!(status: 'paused', claim_hold_at: 1.minute.ago, owner: users(:viewer))
    client = FakeClient.new('PRINTING')

    assert_no_enqueued_jobs(only: ClaimEnforcementWebhookJob) do
      assert_not ClaimEnforcement.release!(@job, client:)
    end

    assert_empty client.calls
    assert_not @job.reload.claim_held?
  end

  test 'does not continue a print that is also held for its filament' do
    @job.update!(status: 'paused', claim_hold_at: 1.minute.ago, filament_hold_at: 1.minute.ago,
                 filament_hold_reason: 'ABS needs ventilation.', owner: users(:viewer))
    client = FakeClient.new('PAUSED')

    assert_not ClaimEnforcement.release!(@job, client:)
    assert_empty client.calls
    assert_not @job.reload.claim_held?
    assert_predicate @job, :filament_held?
  end

  test 'does not continue an unclaimed print' do
    @job.update!(status: 'paused', claim_hold_at: 1.minute.ago)
    client = FakeClient.new('PAUSED')

    assert_not ClaimEnforcement.release!(@job, client:)
    assert_empty client.calls
    assert_predicate @job.reload, :claim_held?
  end

  test 'a second release for the same claim does nothing' do
    @job.update!(status: 'paused', claim_hold_at: 1.minute.ago, owner: users(:viewer))
    client = FakeClient.new('PAUSED')

    assert ClaimEnforcement.release!(Job.find(@job.id), client:)
    assert_not ClaimEnforcement.release!(Job.find(@job.id), client:)

    assert_equal [[:resume, 5]], client.calls
    assert_equal 1, @job.events.where(reason: 'claim_continued').count
    assert_equal 'printing', @job.reload.status
  end
end
