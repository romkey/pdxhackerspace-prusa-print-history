# The newest camera photo of a printer: the running job's latest progress photo, else the
# rolling idle photo. Callers decide whether it is recent enough to show (PhotoCapture#stale?).
module PrinterLatestPhoto
  def self.for(printer, job)
    progress = job.photo_captures.progress.reverse_chronological.first if job
    progress || printer.photo_captures.idle.reverse_chronological.first
  end
end
