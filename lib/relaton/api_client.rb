# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"

require_relative "version"
require_relative "core/request_error"
require_relative "db"

module Relaton
  # HTTP client for api.relaton.org (OpenAPI 3.0.0): the document lookup,
  # the search/resolve/discovery endpoints, the document relations, the
  # citation endpoints and the validation endpoint.
  #
  # Content negotiation (RFC 9110): the representation-bearing resources
  # accept `Accept: application/json` (default), `application/relaton+xml`
  # and `application/yaml` (`#document`), and `text/markdown` (`#validate`,
  # with the `?format=` query as the fallback). A JSON-only endpoint's
  # non-JSON `--format` is a client-side transformation, not conneg.
  #
  # Pagination: `#each_page` follows the `next_cursor` every cursor-paged
  # endpoint (`v3/documents`, `v3/search`, `v3/documents/keys`, `v3/resolve`)
  # returns in its JSON body.
  class ApiClient
    # A non-2xx answer (or an unreadable one) from the API.
    class Error < StandardError
      # @return [Integer, nil] the HTTP status of the answer, nil for a
      #   transport failure
      attr_reader :status

      def initialize(message, status: nil)
        super(message)
        @status = status
      end
    end

    # The API answered 404: no such document/resource.
    class NotFound < Error; end

    # The media type of each output format (the `Accept` header value).
    FORMATS = {
      "json" => "application/json",
      "yaml" => "application/yaml",
      "xml" => "application/relaton+xml",
      "markdown" => "text/markdown",
    }.freeze

    # The transport failures that mean the API is unreachable.
    NET_ERRORS = [
      SocketError, Timeout::Error, IOError, SystemCallError,
      OpenSSL::SSL::SSLError, Net::HTTPBadResponse,
      Net::HTTPHeaderSyntaxError, Net::ProtocolError
    ].freeze

    # The statuses that mean "briefly busy, try again": the API's 503
    # dataset-busy overload (relaton#851) and 429. A GET is retried a bounded
    # number of times; a POST is not (it is not idempotent in general).
    RETRY_STATUSES = [429, 503].freeze
    MAX_RETRIES = 2
    RETRY_BACKOFF = 0.5
    # Retry-After can be a minute (the API's import/overload window); a CLI
    # waits at most this long per attempt before asking again.
    MAX_RETRY_WAIT = 5

    Response = Struct.new(:body, :content_type, :status) do
      # @return [Hash] the parsed JSON answer
      def json
        JSON.parse(body)
      end
    end

    # @return [String] the API's base URL (no trailing slash)
    attr_reader :host

    # @param host [String, nil] the API base URL; defaults to
    #   `Relaton::Db.configuration.api_host` (RELATON_API_HOST, else
    #   https://api.relaton.org)
    # @param timeout [Numeric, nil] open and read timeout, seconds
    def initialize(host: nil, timeout: nil)
      cfg = Relaton::Db.configuration
      @host = (host || cfg.api_host).to_s.chomp("/")
      @timeout = timeout || cfg.api_timeout
    end

    # --- documents -------------------------------------------------------

    # One document by key, in the requested representation. The `Accept`
    # header asks for it (content negotiation); `?format=` is passed with
    # it as the API's own selector.
    #
    # @param key [String] the document key ("ISO/IEC 15444-2:2004")
    # @param format [String] json (default), yaml or xml
    # @param flavor [String, nil] a publisher realization of a joint work
    # @return [String] the body in the requested format
    def document(key, format: "json", flavor: nil)
      params = { format: format }
      params[:flavor] = flavor if present?(flavor)
      response("v3/documents/#{escape(key)}", params,
               accept: accept_for(format)).body
    end

    # One page of the key-ordered document list.
    #
    # @return [Hash] the page (`items`, `next_cursor`, `fuzzy_hits`)
    def documents(q: nil, flavor: nil, doctype: nil, status: nil, year: nil,
                  limit: nil, cursor: nil)
      json("v3/documents", compact(
        q: q, flavor: flavor, doctype: doctype, status: status,
        year: year, limit: limit, cursor: cursor,
      ))
    end

    # One page of the relevance-ranked search.
    #
    # @return [Hash] the page (`items`, `next_cursor`, `facets`)
    def search(q, flavor: nil, doctype: nil, status: nil, year: nil,
               semantic: nil, limit: nil, cursor: nil)
      json("v3/search", compact(
        q: q, flavor: flavor, doctype: doctype, status: status,
        year: year, semantic: semantic, limit: limit, cursor: cursor,
      ))
    end

    # The identifier resolve: the parse of `q` and its ranked candidate
    # keys (exact, lookup/slug/docid, dated, undated, subset, supplement,
    # substring, fuzzy); `next_cursor` continues the ranked list.
    #
    # @return [Hash] the resolve answer
    def resolve(q, flavor: nil, limit: nil, cursor: nil)
      json("v3/resolve", compact(q: q, flavor: flavor, limit: limit, cursor: cursor))
    end

    # The facet counts of the document set.
    #
    # @return [Hash] `{"facets" => ...}`
    def facets(q: nil, flavor: nil, year: nil, doctype: nil)
      json("v3/documents/facets", compact(
        q: q, flavor: flavor, year: year, doctype: doctype,
      ))
    end

    # One page of a flavor's document keys.
    #
    # @return [Hash] the page (`keys`, `next_cursor`, `total`)
    def keys(flavor:, limit: nil, cursor: nil)
      json("v3/documents/keys", compact(
        flavor: flavor, limit: limit, cursor: cursor,
      ))
    end

    # The realizations (publisher manifestations) of a joint work.
    def realizations(key)
      json("v3/documents/#{escape(key)}/realizations")
    end

    # The edition/status timeline of a document.
    def timeline(key)
      json("v3/documents/#{escape(key)}/timeline")
    end

    # The document-relation graph around a key.
    #
    # @param depth [Integer, nil] the graph depth
    # @param types [String, Array<String>, nil] the edge types
    def graph(key, depth: nil, types: nil)
      types = types.join(",") if types.is_a?(Array)
      json("v3/documents/#{escape(key)}/graph",
           compact(depth: depth, types: types))
    end

    # The citation chain of a document (what cites it and what it cites).
    def chain(key)
      json("v3/citations/#{escape(key)}/chain")
    end

    # Format a document's record in a citation style.
    #
    # @param key [String] the document key
    # @param record [Hash, nil] an inline record instead of the look-up
    # @param style [String, nil] the citation style
    # @param lang [String, nil] the citation language
    # @return [Hash] the cite answer
    def cite(key:, record: nil, style: nil, lang: nil)
      json("v3/cite", {}, method: :post,
           body: compact(key: key, record: record, style: style,
                         lang: lang))
    end

    # Validate citations. With `format: "markdown"` the API answers its
    # markdown report (the `?format=markdown` query), else JSON.
    #
    # @param references [Array<String>, nil] the citations
    # @param text [String, nil] a block of citations (one per line)
    # @param style [String, nil] the citation style
    # @param lang [String, nil] the citation language
    # @param format [String, nil] json or markdown
    # @return [String] the body (markdown or JSON)
    def validate(references: nil, text: nil, style: nil, lang: nil,
                 format: nil)
      params = format ? { format: format } : {}
      accept = format ? accept_for(format) : nil
      response("v3/validate", params, method: :post,
               body: compact(references: references, text: text,
                             style: style, lang: lang),
               accept: accept).body
    end

    # --- collections -----------------------------------------------------

    def collections
      json("collections")
    end

    def collection_manifest(collection)
      json("collections/#{escape(collection)}/manifest")
    end

    # The record bytes of a collection entry. The API serves the stored
    # record file itself (Relaton XML or YAML), not a JSON wrapper.
    #
    # @param collection [String] the collection (flavor) name
    # @param key [String] the entry key from the collection manifest
    # @return [String] the record bytes
    def collection_entry(collection, key)
      response("collections/#{escape(collection)}/entries/#{escape(key)}").body
    end

    # --- service ---------------------------------------------------------

    # The per-flavor coverage and freshness.
    def flavors
      json("v3/flavors")
    end

    # The API and model versions.
    def version
      json("v3/version")
    end

    # The service status.
    def status
      json("v3/status")
    end

    # --- pagination ------------------------------------------------------

    # Iterate every page of a cursor-paginated endpoint (`v3/documents`,
    # `v3/search`, `v3/documents/keys`, `v3/resolve`): the next page is
    # read at the `next_cursor` the previous answer carries, until it is
    # exhausted.
    #
    # @param path [String] the endpoint path ("v3/search")
    # @param params [Hash] the query parameters
    # @yieldparam page [Hash] one page
    # @return [Enumerator, nil] an Enumerator without a block
    def each_page(path, **params)
      return enum_for(:each_page, path, **params) unless block_given?

      cursor = params.delete(:cursor)
      loop do
        query = compact(**params)
        query[:cursor] = cursor if present?(cursor)
        page = json(path, query)
        yield page
        cursor = page["next_cursor"]
        break unless present?(cursor)
      end
    end

    # Every element of a cursor-paginated list endpoint across all pages.
    #
    # @param path [String] the endpoint path
    # @param field [String] the array in the page ("items", "keys")
    # @param params [Hash] the query parameters
    # @return [Array] every element of the list
    def all_items(path, field: "items", **params)
      each_page(path, **params).flat_map { |page| page[field] || [] }
    end

    # --- low level -------------------------------------------------------

    # One JSON endpoint's parsed answer.
    def json(path, params = {}, method: :get, body: nil)
      response(path, params, method: method, body: body).json
    end

    # One endpoint's raw answer (the Response struct).
    def response(path, params = {}, method: :get, body: nil, accept: nil)
      uri = uri_for(path, params)
      res = request_with_retry(uri, method, body, accept)
      check!(res)
      Response.new(res.body.to_s, res["Content-Type"], res.code.to_i)
    end

    private

    # A transient 429/503 on a GET is retried a bounded number of times,
    # waiting for Retry-After (capped at MAX_RETRY_WAIT) when the API names
    # it, else a short backoff.
    def request_with_retry(uri, method, body, accept)
      attempt = 0
      loop do
        res = request(method, uri, body, accept)
        return res unless method == :get && retryable_status?(res) &&
                          attempt < MAX_RETRIES

        attempt += 1
        sleep retry_delay(res, attempt)
      end
    end

    def retryable_status?(res)
      RETRY_STATUSES.include?(res.code.to_i)
    end

    def retry_delay(res, attempt)
      after = Float(res["Retry-After"].to_s, exception: false)
      return [after, MAX_RETRY_WAIT].min if after && after.positive?

      RETRY_BACKOFF * attempt
    end

    def request(method, uri, body, accept)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = @timeout
      http.read_timeout = @timeout
      req = build_request(method, uri, body, accept)
      http.request(req)
    rescue *NET_ERRORS => e
      raise Relaton::RequestError, "Could not access #{uri}: #{e.message}"
    end

    def build_request(method, uri, body, accept)
      req = if method == :post
              Net::HTTP::Post.new(uri)
            else
              Net::HTTP::Get.new(uri)
            end
      req["Accept"] = accept || FORMATS["json"]
      req["User-Agent"] = "relaton/#{Relaton::VERSION}"
      if method == :post
        req["Content-Type"] = "application/json"
        req.body = JSON.generate(body || {})
      end
      req
    end

    def check!(res)
      return if res.is_a?(Net::HTTPSuccess)

      status = [res.code, res.message].compact.join(" ").strip
      detail = problem_detail(res.body)
      message = "#{status}: #{detail || res.body.to_s[0, 200]}"
      klass = res.code == "404" ? NotFound : Error
      raise klass.new(message, status: res.code.to_i)
    end

    # RFC 9457 problem+json (`detail`/`title`), else the API's zod
    # validation answer (`{"success":false,"error":{"message":…}}`): the
    # human text of the answer.
    def problem_detail(body)
      parsed = JSON.parse(body.to_s)
      return unless parsed.is_a?(Hash)

      parsed["detail"] || parsed["title"] ||
        parsed.dig("error", "message") || parsed["message"]
    rescue JSON::ParserError
      nil
    end

    def uri_for(path, params)
      uri = URI.parse("#{@host}/#{path}")
      params = compact(params)
      uri.query = URI.encode_www_form(params) unless params.empty?
      uri
    end

    def accept_for(format)
      FORMATS.fetch(format.to_s, format.to_s)
    end

    # One path segment: `/` and `:` are escaped, a space is `%20`.
    def escape(key)
      URI.encode_www_form_component(key.to_s).gsub("+", "%20")
    end

    def compact(hash)
      hash.reject { |_, value| value.nil? || (value.respond_to?(:empty?) && value.empty?) }
    end

    def present?(value)
      !value.nil? && !(value.respond_to?(:empty?) && value.empty?)
    end
  end
end
