# The filtered printer syslog messages for the admin log page.
class PrinterLogListing
  PAGE_SIZE = 100
  UNIDENTIFIED = 'unidentified'.freeze

  attr_reader :printer, :query

  delegate :count, to: :messages

  def initialize(params)
    @unidentified = params[:printer] == UNIDENTIFIED
    @printer = Printer.find_by(id: params[:printer]) unless @unidentified
    @problems = params[:show] == 'problems'
    @query = params[:q].to_s.strip.presence
  end

  def problems? = @problems
  def unidentified? = @unidentified

  # The filters as URL parameters, with some of them replaced.
  def to_params(**changes)
    current = { printer: unidentified? ? UNIDENTIFIED : printer&.id, show: ('problems' if problems?), q: query }
    current.merge(changes).compact
  end

  def filter_count
    to_params.size
  end

  # Newest first.
  def results(pagy)
    messages.recent.includes(:printer).offset(pagy.offset).limit(pagy.limit)
  end

  private

  def messages
    scope = PrinterSyslogMessage.all
    scope = scope.unidentified if unidentified?
    scope = scope.where(printer: printer) if printer
    scope = scope.problems if problems?
    scope = scope.where('text ILIKE ?', "%#{PrinterSyslogMessage.sanitize_sql_like(query)}%") if query
    scope
  end
end
