require 'net/http'
require 'uri'
require 'json'

module PrusaConnect
  # Client for the undocumented Prusa Connect web API (connect.prusa3d.com/app/...).
  # Endpoints, OAuth parameters and field names come from the community-reverse-engineered
  # spec published with https://github.com/dcode/python-prusa-connect-sdk-client — this is an
  # independent implementation, not a port. Prusa can change the API without notice, so callers
  # must treat every failure as non-fatal.
  class ApiClient
    DEFAULT_TIMEOUT = 15
    BASE_URL = ENV.fetch('PRUSA_CONNECT_API_URL', 'https://connect.prusa3d.com')
    TOKEN_URL = ENV.fetch('PRUSA_ACCOUNT_TOKEN_URL', 'https://account.prusa3d.com/o/token/')
    # Public OAuth client id of the Connect web app (PKCE, no secret).
    CLIENT_ID = 'MRHTlZhZqkNrrQ6FUPtjyusAz8nc59ErHXP8XkS4'.freeze

    def initialize(credential: PrusaConnectCredential.current, timeout: DEFAULT_TIMEOUT)
      @credential = credential
      @timeout = timeout
    end

    def configured?
      @credential&.configured? || false
    end

    def printers
      get('/app/printers').fetch('printers', [])
    end

    def printer(uuid)
      get("/app/printers/#{uuid}")
    end

    def jobs(uuid)
      get("/app/printers/#{uuid}/jobs").fetch('jobs', [])
    end

    def notifications(limit: 20)
      get('/app/notifications', limit: limit).fetch('notifications', [])
    end

    # Runs G-code (one command per line) on the printer without starting a print.
    def send_gcode(uuid, gcode)
      result = post("/app/printers/#{uuid}/commands/sync", command: 'SEND_GCODE', kwargs: { gcode: gcode })
      event = result['event']
      outcome = event.is_a?(Hash) ? event['event'] : nil
      return true unless %w[REJECTED FAILED].include?(outcome)

      raise Error, "The printer refused G-code from Prusa Connect: #{event['reason'].presence || outcome.downcase}"
    end

    private

    def get(path, params = {})
      uri = URI("#{BASE_URL}#{path}")
      uri.query = URI.encode_www_form(params) if params.any?
      authorized_request(Net::HTTP::Get.new(uri), "GET #{path}")
    end

    def post(path, payload)
      request = Net::HTTP::Post.new(URI("#{BASE_URL}#{path}"))
      request['Content-Type'] = 'application/json'
      request.body = payload.to_json
      authorized_request(request, "POST #{path}")
    end

    def authorized_request(request, label)
      raise AuthError, 'Prusa Connect refresh token is not configured' unless configured?

      response = perform_authorized(request)
      response = perform_authorized(request, force_refresh: true) if response.is_a?(Net::HTTPUnauthorized)
      parse(response, label)
    rescue Errno::ECONNREFUSED, Net::OpenTimeout, Net::ReadTimeout, SocketError, JSON::ParserError => e
      raise Error, "Prusa Connect request failed: #{e.class} #{e.message}"
    end

    def perform_authorized(request, force_refresh: false)
      request['Authorization'] = "Bearer #{access_token(force_refresh: force_refresh)}"
      request['Accept'] = 'application/json'
      perform(request.uri, request)
    end

    def parse(response, label)
      case response
      when Net::HTTPSuccess then JSON.parse(response.body.presence || '{}')
      when Net::HTTPUnauthorized then raise AuthError, 'Prusa Connect rejected the access token'
      else raise Error, "Prusa Connect #{label} failed: #{response.code} #{response.message}"
      end
    end

    def access_token(force_refresh: false)
      return @credential.access_token if !force_refresh && @credential.access_token_fresh?

      refresh!(@credential.access_token)
      @credential.access_token
    end

    # Prusa replaces the refresh token on every use, so two jobs must never refresh with the
    # same one: the second waits here, then finds the first one's new access token.
    def refresh!(stale_token)
      failure = @credential.with_lock do
        next if @credential.access_token_fresh? && @credential.access_token != stale_token

        request_tokens
      end
      # Outside the lock's transaction, which would roll back the recorded error.
      raise_refresh_failure!(failure) if failure
    end

    # Stores new tokens, or returns the response that refused them.
    def request_tokens
      uri = URI(TOKEN_URL)
      request = Net::HTTP::Post.new(uri)
      request.set_form_data(grant_type: 'refresh_token', refresh_token: @credential.refresh_token, client_id: CLIENT_ID)
      response = perform(uri, request)
      return response unless response.is_a?(Net::HTTPSuccess)

      body = JSON.parse(response.body)
      @credential.store_tokens!(
        access_token: body.fetch('access_token'),
        expires_in: body['expires_in'] || 3600,
        refresh_token: body['refresh_token']
      )
      nil
    end

    def raise_refresh_failure!(response)
      message = "Prusa account token refresh failed: #{response.code} #{response.message}"
      @credential.record_error!(message)
      raise AuthError, message if [400, 401].include?(response.code.to_i)

      raise Error, message
    end

    def perform(uri, request)
      Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == 'https',
                                              open_timeout: @timeout, read_timeout: @timeout) do |http|
        http.request(request)
      end
    end
  end
end
