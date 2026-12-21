require 'test_helper'

class PrinterPhotoCaptureTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @printer = printers(:prusa_xl)
    @job = jobs(:active_xl)
    @snapshot = {
      io: StringIO.new('JPEG-BYTES'),
      filename: 'camera.jpg',
      content_type: 'image/jpeg'
    }
  end

  test 'stores progress photos for active jobs' do
    PrinterCamera.stub(:snapshot, @snapshot) do
      assert_difference -> { @job.photo_captures.progress.count } => 1 do
        PrinterPhotoCapture.capture!(@printer, job: @job)
      end
    end

    capture = @job.photo_captures.progress.last

    assert capture.image.attached?
    assert_equal 'JPEG-BYTES', capture.image.download
  end

  test 'keeps all progress photos while a job is active' do
    PrinterCamera.stub(:snapshot, @snapshot) do
      2.times { PrinterPhotoCapture.capture!(@printer, job: @job) }
    end

    assert_equal 2, @job.photo_captures.progress.count
  end

  test 'replaces idle photos when no job is active' do
    PrinterCamera.stub(:snapshot, @snapshot) do
      2.times { PrinterPhotoCapture.capture!(@printer, job: nil) }
    end

    assert_equal 1, @printer.photo_captures.idle.count
  end

  test 'does not ask an offline printer with no camera for a photo' do
    @printer.update!(prusalink_key: 'secret', camera_url: nil, prusalink_reachable: false)

    PrinterCamera.stub(:snapshot, ->(*) { flunk 'should not fetch a snapshot' }) do
      assert_no_difference -> { PhotoCapture.count } do
        PrinterPhotoCapture.capture!(@printer, job: @job)
      end
    end
  end

  test 'does nothing when camera fetch fails' do
    PrinterCamera.stub(:snapshot, nil) do
      assert_no_difference -> { PhotoCapture.count } do
        PrinterPhotoCapture.capture!(@printer, job: @job)
      end
    end
  end

  test 'a failed capture is reported to camera health' do
    PrinterCamera.stub(:snapshot, nil) do
      PrinterPhotoCapture.capture!(@printer, job: @job)
    end

    assert_not_nil @printer.reload.camera_failing_since
  end

  test 'a good capture resolves an open camera problem' do
    PrinterCameraHealth.record_failure!(@printer, at: 10.minutes.ago)
    PrinterCameraHealth.record_failure!(@printer)
    issue = @printer.reload.camera_issue

    PrinterCamera.stub(:snapshot, @snapshot) do
      PrinterPhotoCapture.capture!(@printer, job: @job)
    end

    assert issue.reload.resolved_problem?
    assert_nil @printer.reload.camera_failing_since
  end

  test 'enqueues Prusa Connect upload for progress photos when configured' do
    @printer.update!(prusa_connect_token: 'camera-token-12345678')

    PrinterCamera.stub(:snapshot, @snapshot) do
      assert_enqueued_with(job: PrusaConnectPhotoUploadJob) do
        PrinterPhotoCapture.capture!(@printer, job: @job)
      end
    end
  end

  test 'does not enqueue Prusa Connect upload without token' do
    PrinterCamera.stub(:snapshot, @snapshot) do
      assert_no_enqueued_jobs only: PrusaConnectPhotoUploadJob do
        PrinterPhotoCapture.capture!(@printer, job: @job)
      end
    end
  end

  test 'enqueues Prusa Connect upload for idle photos when configured' do
    @printer.update!(prusa_connect_token: 'camera-token-12345678')

    PrinterCamera.stub(:snapshot, @snapshot) do
      assert_enqueued_with(job: PrusaConnectPhotoUploadJob) do
        PrinterPhotoCapture.capture!(@printer, job: nil)
      end
    end
  end
end
