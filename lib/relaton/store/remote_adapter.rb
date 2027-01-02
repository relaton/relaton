# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"

require_relative "../yaml_engine"
require_relative "../version"
require_relative "../db"

module Relaton
  module Store
    # The store-protocol remote adapter for api.relaton.org (relaton#555):
    # the HTTP mapping of Lutaml::Store::Protocol::RemoteAdapter against the
    # API's /v3/store endpoints (relaton-api-js#160).
    #
    #   get(key)                   GET  /v3/store/objects/{key}  -> 200 | 404
    #   get(key, if_changed: d)    GET  If-None-Match: "d"       -> 304 => nil
    #   put(key, value)            PUT  /v3/store/objects/{key}  -> 200/201
    #   put_if_unchanged(k, v, d)  PUT  If-Match: "d" (If-None-Match: * when d
    #                              is nil) -> 412 => ConflictError
    #   delete(key)                DELETE -> 204 | 404
    #   digest(key)                HEAD -> ETag (the digest), 404 => nil
    #   journal(since:)            GET  /v3/store/journal?since=seq -> NDJSON
    #   generation                 GET  /v3/store/generation -> the epoch
    #
    # The value of a key is the document JSON. The API's write half (PUT,
    # DELETE) is admin-gated: pass `token:` to send it as the Bearer
    # credential. The API answers `problem+json` on failure; the adapter
    # raises Error with the status, and ConflictError for a 412 (the protocol's
    # digest-conflict signal).
    class RemoteAdapter < Lutaml::Store::Protocol::RemoteAdapter
      # Sentinel for `set(key, value)` (unconditional) vs `set(key, value,
      # if_unchanged: nil)` (the key must not exist).
      UNSET = Object.new.freeze

      NET_ERRORS = [
        SocketError, Timeout::Error, IOError, SystemCallError,
        OpenSSL::SSL::SSLError, Net::HTTPBadResponse,
        Net::HTTPHeaderSyntaxError, Net::ProtocolError
      ].freeze
      RETRY_STATUSES = [429, 503].freeze
      MAX_RETRIES = 2
      RETRY_BACKOFF = 0.5
      MAX_RETRY_WAIT = 5
      # The API's page-size cap for /v3/store/keys.
      KEY_PAGE_MAX = 10_000

      Response = Struct.new(:status, :body, :headers) do
        def header(name)
          headers[name.to_s.downcase]
        end
      end

      # @return [String] the API's base URL (no trailing slash)
      attr_reader :base
      # @return [String, nil] the admin bearer token for the write half
      attr_reader :token

      # @param base [String, nil] the API base URL; defaults to
      #   `Relaton::Db.configuration.api_host`
      # @param token [String, nil] admin token for PUT/DELETE
      # @param timeout [Numeric, nil] open and read timeout, seconds
      def initialize(base: nil, token: nil, timeout: nil)
        cfg = Relaton::Db.configuration
        @base = (base || cfg.api_host).to_s.chomp("/")
        @token = token
        @timeout = timeout || cfg.api_timeout
        super({})
      end

      # The stored value of a key (the document JSON parsed). With
      # `if_changed:` (the digest the caller holds) the API answers 304 when
      # the stored digest is that digest, and the adapter answers nil.
      #
      # @return [Object, nil]
      def get(key, if_changed: nil)
        headers = {}
        headers["If-None-Match"] = quote(if_changed) if if_changed
        res = request(:get, object_path(key), headers: headers)
        return nil if [304, 404].include?(res.status)

        check!(res)
        JSON.parse(res.body)
      end

      # The key's current digest (HEAD), or nil when the key is not stored.
      def digest(key)
        res = request(:head, object_path(key))
        return nil if res.status == 404

        check!(res)
        etag_digest(res)
      end

      def exists?(key)
        !digest(key).nil?
      end

      # Store a value unconditionally. Returns the stored digest.
      def put(key, value)
        res = request(:put, object_path(key), body: JSON.generate(value),
                                                    headers: json_headers)
        check!(res)
        etag_digest(res) || Lutaml::Store::Protocol.digest(value)
      end

      # `set(key, value)` is an unconditional put; `set(key, value,
      # if_unchanged: d)` is put_if_unchanged (d nil: the key must not exist).
      def set(key, value, if_unchanged: UNSET)
        return put(key, value) if if_unchanged.equal?(UNSET)

        put_if_unchanged(key, value, if_unchanged)
      end

      # Store a value only when the stored digest is `digest` (nil: the key
      # must not exist). Raises ConflictError on the API's 412.
      def put_if_unchanged(key, value, digest)
        headers = json_headers
        if digest.nil?
          headers["If-None-Match"] = "*"
        else
          headers["If-Match"] = quote(digest)
        end
        res = request(:put, object_path(key), body: JSON.generate(value),
                                                    headers: headers)
        conflict!(key) if res.status == 412
        check!(res)
        etag_digest(res) || Lutaml::Store::Protocol.digest(value)
      end

      # Delete a key; a 404 (already gone) answers false. With `if_match:`
      # the delete is conditional on the stored digest (412 => ConflictError).
      def delete(key, if_match: nil)
        headers = {}
        headers["If-Match"] = quote(if_match) if if_match
        headers["Authorization"] = "Bearer #{@token}" if @token
        res = request(:delete, object_path(key), headers: headers)
        return false if res.status == 404

        conflict!(key) if res.status == 412
        check!(res)
        true
      end

      # Every journal record after `since` (exclusive), across pages.
      #
      # @return [Array<Lutaml::Store::Protocol::JournalEntry>]
      def journal(since: 0, limit: nil)
        entries = []
        cursor = since
        loop do
          params = { since: cursor }
          params[:limit] = limit if limit
          res = request(:get, "/v3/store/journal", params: params)
          check!(res)
          lines = res.body.to_s.lines.map(&:strip).reject(&:empty?)
          break if lines.empty?

          lines.each do |line|
            entry = Lutaml::Store::Protocol::JournalEntry.from_json(line)
            entries << entry
            cursor = entry.seq if entry.seq
          end
          break unless res.header("link").to_s.include?('rel="next"')
        end
        entries
      end

      # The store state: `{"generation" => Integer, "head_seq" => Integer}`.
      def state
        res = request(:get, "/v3/store/generation")
        check!(res)
        JSON.parse(res.body)
      end

      # The store's generation epoch.
      def generation
        state["generation"]
      end

      # The journal's head seq.
      def head_seq
        state["head_seq"]
      end

      # The key listing with digests, across pages:
      # `[{"key" => ..., "digest" => ...}, ...]`. The default page is the
      # API's maximum (10,000 keys) — the first-adopt walk of the corpus is
      # ~100 requests instead of ~1,000.
      def key_digests(flavor: nil, limit: nil)
        out = []
        cursor = nil
        loop do
          params = { limit: limit || KEY_PAGE_MAX }
          params[:cursor] = cursor if cursor && !cursor.empty?
          params[:flavor] = flavor if flavor
          res = request(:get, "/v3/store/keys", params: params)
          check!(res)
          page = JSON.parse(res.body)
          out.concat(page["items"] || [])
          cursor = page["next_cursor"]
          break if cursor.nil? || cursor.empty?
        end
        out
      end

      # The store's keys (Adapter::Base#keys).
      def keys(flavor: nil)
        key_digests(flavor: flavor).map { |item| item["key"] }
      end

      private

      def object_path(key)
        "/v3/store/objects/#{escape(key)}"
      end

      def escape(key)
        URI.encode_www_form_component(key.to_s).gsub("+", "%20")
      end

      def json_headers
        headers = { "Content-Type" => "application/json" }
        headers["Authorization"] = "Bearer #{@token}" if @token
        headers
      end

      def quote(digest)
        %("#{digest}")
      end

      def etag_digest(res)
        unquote(res.header("etag"))
      end

      def unquote(value)
        return nil if value.nil?

        value.to_s.strip.sub(/\AW\//i, "").delete_prefix('"').delete_suffix('"')
      end

      def conflict!(key)
        raise Lutaml::Store::Protocol::ConflictError,
              "digest conflict for #{key.inspect}"
      end

      def request(method, path, params: nil, headers: {}, body: nil)
        uri = URI.parse("#{@base}#{path}")
        query = compact(params)
        uri.query = URI.encode_www_form(query) unless query.empty?
        attempt = 0
        loop do
          res = perform(method, uri, headers, body)
          if retryable?(method, res) && attempt < MAX_RETRIES
            attempt += 1
            sleep retry_delay(res, attempt)
            next
          end
          return Response.new(res.code.to_i, res.body.to_s, header_hash(res))
        end
      end

      def perform(method, uri, headers, body)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = uri.scheme == "https"
        http.open_timeout = @timeout
        http.read_timeout = @timeout
        http.request(build_request(method, uri, headers, body))
      rescue *NET_ERRORS => e
        raise Relaton::RequestError, "Could not access #{uri}: #{e.message}"
      end

      def build_request(method, uri, headers, body)
        klass = case method
                when :get then Net::HTTP::Get
                when :head then Net::HTTP::Head
                when :put then Net::HTTP::Put
                when :delete then Net::HTTP::Delete
                else raise ArgumentError, "unsupported method #{method.inspect}"
                end
        req = klass.new(uri)
        req["User-Agent"] = "relaton/#{Relaton::VERSION}"
        req["Accept"] = "application/json"
        headers.each { |name, value| req[name] = value }
        req.body = body if body
        req
      end

      def header_hash(res)
        res.each_header.to_h
      end

      def retryable?(method, res)
        %i[get head].include?(method) && RETRY_STATUSES.include?(res.code.to_i)
      end

      def retry_delay(res, attempt)
        after = Float(res["Retry-After"].to_s, exception: false)
        return [after, MAX_RETRY_WAIT].min if after && after.positive?

        RETRY_BACKOFF * attempt
      end

      def check!(res)
        return if (200..299).cover?(res.status)

        detail = problem_detail(res.body)
        message = detail ? "#{res.status}: #{detail}" : res.status.to_s
        raise Error.new(message, status: res.status)
      end

      def problem_detail(body)
        parsed = JSON.parse(body.to_s)
        return unless parsed.is_a?(Hash)

        parsed["detail"] || parsed["title"]
      rescue JSON::ParserError
        nil
      end

      def compact(hash)
        (hash || {}).reject { |_, v| v.nil? || (v.respond_to?(:empty?) && v.empty?) }
      end
    end
  end
end
