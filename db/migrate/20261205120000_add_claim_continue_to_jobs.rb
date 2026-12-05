# A claim on a print paused for one asks the printer to continue it. claim_continue_at is when
# the app last asked (nil once the printer is seen printing, or the app gives up), and
# claim_continue_attempts how many times it has asked, so the poller can retry a continue the
# printer refused or ignored instead of leaving the print paused.
class AddClaimContinueToJobs < ActiveRecord::Migration[8.1]
  def change
    add_column :jobs, :claim_continue_at, :datetime
    add_column :jobs, :claim_continue_attempts, :integer, default: 0, null: false
  end
end
