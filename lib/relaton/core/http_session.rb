# frozen_string_literal: true

require "net/http"

module Relaton
  module Core
    # Per-thread keep-alive Net::HTTP sessions for the api.relaton.org
    # clients (relaton#1010): `ApiClient` and the API tier of `Db`.
    #
    # A session is one started `Net::HTTP` per scheme/host/port, kept in the
    # calling thread's storage — never shared across threads or Ractors, and
    # each fiber keeps its own — and reused by the sequential requests of a
    # paging or compiling run. A request on a connection the peer has closed
    # is retried once on a fresh session.
    module HttpSession
      STORAGE_KEY = :relaton_http_sessions
      # Seconds an idle connection is kept for the next request.
      KEEP_ALIVE = 30
      # The transport failures a stale kept-alive connection raises; the
      # request is retried once on a new connection.
      RECONNECT_ERRORS = [
        EOFError, IOError, SystemCallError, SocketError,
        Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError, Net::ProtocolError
      ].freeze

      class << self
        # Send one request on this thread's persistent session for +uri+.
        #
        # @param uri [URI] the request target (scheme, host, port)
        # @param req [Net::HTTPRequest] the built request
        # @param open_timeout [Numeric, nil]
        # @param read_timeout [Numeric, nil]
        # @return [Net::HTTPResponse]
        def request(uri, req, open_timeout: nil, read_timeout: nil)
          attempts = 0
          begin
            session(uri, open_timeout: open_timeout,
                        read_timeout: read_timeout).request(req)
          rescue *RECONNECT_ERRORS
            close uri
            attempts += 1
            retry if attempts < 2
            raise
          end
        end

        # The started session for +uri+ in this thread, opened on first use.
        #
        # @return [Net::HTTP]
        def session(uri, open_timeout: nil, read_timeout: nil)
          key = session_key uri
          entry = sessions[key]
          if entry && entry[:http].started? &&
             entry[:open_timeout] == open_timeout &&
             entry[:read_timeout] == read_timeout
            return entry[:http]
          end

          close uri
          http = build_http uri, open_timeout, read_timeout
          http.start
          sessions[key] = { http: http, open_timeout: open_timeout,
                            read_timeout: read_timeout }
          http
        end

        # Close and drop this thread's session for +uri+.
        def close(uri)
          entry = sessions.delete session_key(uri)
          return unless entry && entry[:http].started?

          entry[:http].finish
        rescue IOError
          nil
        end

        # Close and drop every session this thread holds (the spec seam).
        def close_all
          sessions.keys.each do |key|
            entry = sessions.delete key
            entry[:http].finish if entry[:http].started?
          rescue IOError
            nil
          end
        end

        private

        # Thread storage is fiber-local in Ruby: each fiber (and so each
        # thread) owns its pool, and a session never crosses between them.
        def sessions
          Thread.current[STORAGE_KEY] ||= {}
        end

        def session_key(uri)
          [uri.scheme, uri.host, uri.port]
        end

        def build_http(uri, open_timeout, read_timeout)
          http = Net::HTTP.new uri.host, uri.port
          http.use_ssl = uri.scheme == "https"
          http.open_timeout = open_timeout if open_timeout
          http.read_timeout = read_timeout if read_timeout
          http.keep_alive_timeout = KEEP_ALIVE
          http
        end
      end
    end
  end
end
