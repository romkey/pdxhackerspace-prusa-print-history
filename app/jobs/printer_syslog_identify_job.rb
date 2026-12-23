require 'socket'

# Works out which printer an unknown syslog sender is, by comparing the address it sent from
# with the printers' hostnames. Finds nothing when Docker hides the sender's address; then the
# stuck filament check or an admin identifies it.
class PrinterSyslogIdentifyJob < ApplicationJob
  queue_as :default

  RESOLVE_TIMEOUT = 3

  def perform(mac, source_ip)
    return if Printer.exists?(syslog_mac: mac)

    matches = Printer.where(syslog_mac: nil, printer_type: 'prusa').select do |printer|
      addresses(printer.hostname).include?(source_ip)
    end
    matches.first.learn_syslog_mac!(mac) if matches.one?
  end

  private

  def addresses(hostname)
    host = URI("http://#{hostname}").hostname
    Addrinfo.getaddrinfo(host, nil, :INET, :DGRAM, timeout: RESOLVE_TIMEOUT).map(&:ip_address)
  rescue SocketError, SystemCallError, URI::Error
    []
  end
end
