# Ties a printer to the MAC address it uses in syslog. The address is learned (from the reply
# to a token only that printer was sent, or from a matching network address) or set by an
# admin; either way, messages already received from it are attributed to the printer.
module PrinterSyslogSender
  extend ActiveSupport::Concern

  MAC_FORMAT = /\A\h{2}(:\h{2}){5}\z/

  included do
    has_many :syslog_messages, class_name: 'PrinterSyslogMessage', dependent: :delete_all, inverse_of: :printer

    normalizes :syslog_mac, with: ->(value) { value.strip.downcase.tr('-', ':').presence }
    validates :syslog_mac, format: { with: MAC_FORMAT, message: 'must look like 10:9c:70:00:00:01' },
                           uniqueness: true, allow_nil: true

    after_update_commit :attribute_syslog_messages, if: :saved_change_to_syslog_mac?
  end

  # Takes the address over from any printer that had it: the caller is sure.
  def learn_syslog_mac!(mac)
    return if mac.blank? || mac == syslog_mac

    transaction do
      Printer.where(syslog_mac: mac).where.not(id: id).find_each { |other| other.update!(syslog_mac: nil) }
      update!(syslog_mac: mac)
    end
  end

  private

  def attribute_syslog_messages
    return if syslog_mac.nil?

    PrinterSyslogMessage.where(mac: syslog_mac).update_all(printer_id: id) # rubocop:disable Rails/SkipsModelValidations
  end
end
