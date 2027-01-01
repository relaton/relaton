# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"

require_relative "version"
require_relative "core/request_error"
require_relative "core/http_session"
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
    # The read-only POSTs the API serves: retrying one after a 429/503 is
    # safe (relaton#1010). Any other POST is not retried.
    RETRYABLE_POST_PATHS = [
      "/v3/documents/batch",
      "/v3/validate",
    ].freeze
    # The most queries one POST /v3/documents/batch request may carry
    # (relaton-api-js BatchDocumentsRequestSchema).
    BATCH_MAX = 100
    # The most references one POST /v3/validate request may carry
    # (relaton-api-js MAX_REFERENCES).
    VALIDATE_MAX = 50
    # The summary line of the API's markdown validate report.
    VALIDATE_SUMMARY = /(\d+) references: (\d+) ok, (\d+) warning, (\d+) error\./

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

    # Many documents in one request: `POST /v3/documents/batch` takes at
    # most 100 queries, so a longer list is split into chunks of 100 and the
    # results merged in input order with the summed summary counts.
    #
    # @param queries [Array<String>] document keys or identifier strings
    # @param format [String] json (default), yaml, bibtex, ris or csl-json
    # @param select [Array<String>, nil] top-level record fields (json only)
    # @return [Hash] `{"results" => [...], "summary" => {"total", "found",
    #   "not_found"}}`, the results in the order of `queries`
    def documents_batch(queries, format: "json", select: nil)
      queries = Array(queries)
      results = []
      summary = { "total" => 0, "found" => 0, "not_found" => 0 }
      queries.each_slice(BATCH_MAX) do |chunk|
        answer = json("v3/documents/batch", {}, method: :post,
                      body: compact(queries: chunk, format: format,
                                    select: select))
        results.concat(Array(answer["results"]))
        merge_batch_summary summary, answer
      end
      { "results" => results, "summary" => summary }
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
    # markdown report (the `?format=markdown` query), else JSON. The API
    # takes at most VALIDATE_MAX references in one request, so a longer
    # list is split into chunks of 50 and the reports merged into one
    # (results in input order, summary counts summed).
    #
    # @param references [Array<String>, nil] the citations
    # @param text [String, nil] a block of citations (one per line)
    # @param style [String, nil] the citation style
    # @param lang [String, nil] the citation language
    # @param format [String, nil] json or markdown
    # @return [String] the body (markdown or JSON)
    def validate(references: nil, text: nil, style: nil, lang: nil,
                 format: nil)
      list = validate_list references, text
      if list.length <= VALIDATE_MAX
        return validate_request(references: references, text: text,
                                style: style, lang: lang, format: format)
      end

      validate_chunks list, style: style, lang: lang, format: format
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

    # The references of a validate call: the list when given, else the
    # non-empty lines of `text` (the API's own splitReferences rule).
    def validate_list(references, text)
      refs = Array(references).map { |r| r.to_s.strip }.reject(&:empty?)
      return refs if refs.any?

      text.to_s.split(/\r?\n/).map(&:strip).reject(&:empty?)
    end

    def validate_request(references:, text:, style:, lang:, format:)
      params = format ? { format: format } : {}
      accept = format ? accept_for(format) : nil
      response("v3/validate", params, method: :post,
               body: compact(references: references, text: text,
                             style: style, lang: lang),
               accept: accept).body
    end

    # One request per 50 references, the answers merged in input order.
    def validate_chunks(list, style:, lang:, format:)
      answers = list.each_slice(VALIDATE_MAX).map do |chunk|
        validate_request(references: chunk, text: nil, style: style,
                         lang: lang, format: format)
      end
      if format.to_s == "markdown"
        merge_markdown_reports answers
      else
        merge_validate_reports answers
      end
    end

    def merge_batch_summary(summary, answer)
      part = answer.is_a?(Hash) ? answer["summary"] : nil
      if part.is_a?(Hash)
        summary.each_key { |key| summary[key] += part[key].to_i }
        return
      end

      rows = answer.is_a?(Hash) && answer["results"].is_a?(Array) ?
        answer["results"] : []
      found = rows.count do |row|
        row.is_a?(Hash) && row["status"] == "found"
      end
      summary["total"] += rows.length
      summary["found"] += found
      summary["not_found"] += rows.length - found
    end

    def merge_validate_reports(answers)
      report = { "summary" => { "total" => 0, "ok" => 0, "warning" => 0,
                                "error" => 0 }, "results" => [] }
      answers.each do |body|
        part = JSON.parse(body)
        merge_validate_summary report["summary"], part
        report["results"].concat(Array(part["results"]))
      end
      JSON.generate report
    end

    def merge_validate_summary(summary, part)
      part_summary = part["summary"]
      if part_summary.is_a?(Hash)
        summary.each_key { |key| summary[key] += part_summary[key].to_i }
        return
      end

      rows = Array(part["results"])
      summary["total"] += rows.length
      rows.each do |row|
        verdict = row.is_a?(Hash) ? row["verdict"].to_s : ""
        summary[verdict] += 1 if summary.key?(verdict)
      end
    end

    # The API's markdown report (`reportMarkdown`) merged: the summary counts
    # summed, the table rows concatenated and renumbered.
    def merge_markdown_reports(answers)
      summary = { "total" => 0, "ok" => 0, "warning" => 0, "error" => 0 }
      rows = []
      answers.each do |body|
        lines = body.to_s.split("\n")
        merge_markdown_summary summary, lines
        separator = lines.index { |line| line.start_with?("|---|") }
        next unless separator

        lines[(separator + 1)..].each do |row|
          next if row.strip.empty?

          rows << row.sub(/\A\|\s*\d+\s*\|/, "| #{rows.length + 1} |")
        end
      end
      markdown_report summary, rows
    end

    def merge_markdown_summary(summary, lines)
      line = lines.find { |l| l.match?(VALIDATE_SUMMARY) }
      return unless line

      match = line.match(VALIDATE_SUMMARY)
      %w[total ok warning error].each_with_index do |key, index|
        summary[key] += match[index + 1].to_i
      end
    end

    def markdown_report(summary, rows)
      [
        "# Citation validation", "",
        "#{summary['total']} references: #{summary['ok']} ok, " \
        "#{summary['warning']} warning, #{summary['error']} error.", "",
        "| # | Reference | Verdict | Record | Notes |",
        "|---|---|---|---|---|",
        *rows,
      ].join("\n") + "\n"
    end

    # A transient 429/503 on a GET or on a read-only POST (the batch and
    # validate endpoints) is retried a bounded number of times, waiting for
    # Retry-After (capped at MAX_RETRY_WAIT) when the API names it, else a
    # short backoff. Any other POST is not retried (relaton#1010).
    def request_with_retry(uri, method, body, accept)
      attempt = 0
      loop do
        res = request(method, uri, body, accept)
        return res unless retryable_request?(method, uri, res) &&
                          attempt < MAX_RETRIES

        attempt += 1
        sleep retry_delay(res, attempt)
      end
    end

    def retryable_request?(method, uri, res)
      retryable_status?(res) &&
        (method == :get || RETRYABLE_POST_PATHS.include?(uri.path))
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
      req = build_request(method, uri, body, accept)
      Core::HttpSession.request(uri, req, open_timeout: @timeout,
                                           read_timeout: @timeout)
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
