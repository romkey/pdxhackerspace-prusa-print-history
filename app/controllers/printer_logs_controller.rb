# What the printers have sent over syslog, for admins.
class PrinterLogsController < ApplicationController
  before_action :require_admin

  def index
    @listing = PrinterLogListing.new(params)
    @pagy = Pagy::Offset.new(count: @listing.count, page: params[:page], limit: PrinterLogListing::PAGE_SIZE,
                             request: Pagy::Request.new(request:))
    @messages = @listing.results(@pagy)
    @printers = Printer.where(printer_type: 'prusa').ordered
    @unidentified_senders = PrinterSyslogMessage.unidentified_senders
  end

  # Says which printer an unknown sender is.
  def identify
    printer = Printer.find(params.expect(:printer_id))
    printer.learn_syslog_mac!(params.expect(:mac).downcase)
    redirect_to printer_logs_path(printer: printer.id),
                notice: "Messages from that address now belong to #{printer.name}."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to printer_logs_path, alert: e.record.errors.full_messages.to_sentence
  end
end
