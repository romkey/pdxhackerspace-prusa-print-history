# One syslog message from a printer, written in batches by PrinterSyslog::Recorder. printer is
# nil until the sender's MAC address is matched to one (PrinterSyslogSender).
class PrinterSyslogMessage < ApplicationRecord
  belongs_to :printer, optional: true

  scope :recent, -> { order(received_at: :desc, id: :desc) }
  scope :problems, -> { where(problem: true) }
  scope :unidentified, -> { where(printer_id: nil) }

  Sender = Data.define(:mac, :source_ip, :count, :last_seen)

  # Printers heard from but not matched to one in the app.
  def self.unidentified_senders
    unidentified.where.not(mac: nil).group(:mac).order(:mac)
                .pluck(:mac, Arel.sql('MAX(source_ip)'), Arel.sql('COUNT(*)'), Arel.sql('MAX(received_at)'))
                .map { |row| Sender.new(*row) }
  end

  def interpretation
    @interpretation ||= PrinterSyslog::Interpreter.call(component: component, text: text, severity: severity)
  end
end
