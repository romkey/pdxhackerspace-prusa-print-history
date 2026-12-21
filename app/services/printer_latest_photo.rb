# The newest camera photo of a printer, whether taken during a print or while idle. Right after
# a print ends that is the print's last photo, not the idle one from before it started.
# Callers decide whether it is recent enough to show (PhotoCapture#stale?) and who may see it
# (ApplicationHelper#camera_photo_visible?).
module PrinterLatestPhoto
  def self.for(printer)
    printer.photo_captures.reverse_chronological.first
  end
end
