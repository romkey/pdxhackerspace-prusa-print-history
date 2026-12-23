namespace :syslog do
  desc 'Listen for printer syslog messages (the syslog sidecar). SYSLOG_LISTEN_PORT overrides the port.'
  task listen: :environment do
    trap('TERM') { exit }
    port = ENV.fetch('SYSLOG_LISTEN_PORT', PrinterSyslog::Listener::DEFAULT_PORT).to_i
    PrinterSyslog::Listener.new(port: port).run
  end
end
