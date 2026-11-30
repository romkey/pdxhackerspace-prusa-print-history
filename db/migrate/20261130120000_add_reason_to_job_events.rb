class AddReasonToJobEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :job_events, :reason, :string
  end
end
