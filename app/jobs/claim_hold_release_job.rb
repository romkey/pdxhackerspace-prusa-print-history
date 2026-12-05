# Continues a print that claim enforcement paused, once it has been claimed. Failures aren't
# retried here: the poller asks again while the printer is still stopped (ClaimEnforcement).
class ClaimHoldReleaseJob < ApplicationJob
  queue_as :default

  def perform(job_id)
    job = Job.find_by(id: job_id)
    return if job.nil?

    ClaimEnforcement.release!(job)
  end
end
