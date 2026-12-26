require "net/http"
require_relative "../core"
require_relative "../json"

require_relative "../shareable"

module Relaton
  module Eu
    #
    # The EU Publications Office CELLAR SPARQL endpoint, for the crawler.
    #
    # A page holds sector-3 regulations, directives and decisions (CELEX
    # types R, L and D) of one scope, one row a work, ordered by CELEX: one
    # year (`#each_row`), or the works CELLAR changed since a time
    # (`#each_modified_row`, by `cmr:lastModificationDate`), or the works of
    # given CELEX numbers (`#each_celex_row`). A field with
    # many values (entry-into-force dates, authors, repealed and amended
    # acts) is one `GROUP_CONCAT` string.
    #
    # A property name with a hyphen is written as a full IRI. The endpoint
    # (Virtuoso) misreads `cdm:resource_legal_date_entry-into-force` as a
    # prefixed name: it answers, but with values from no such property.
    #
    class Cellar
      URL = "https://publications.europa.eu/webapi/rdf/sparql".freeze
      # Rows a request. A year has at most about 5,200 works (1988), and a
      # page of 1,000 answers in 4 s to more than 100 s (docs/eu.md).
      ROWS = 1000
      # One request at a time, one a second: the endpoint is public.
      GAP = 1
      ATTEMPTS = 5
      SCOPE_ATTEMPTS = 10
      # The attempts of #each_celex_row. About 6 of 10 answers came from a
      # replica with missing works (2026-12-26), so 20 answers all miss a
      # work about 4 times in 100,000.
      LOOKUP_ATTEMPTS = 20
      # The CELEX numbers of one lookup request: a request is a GET, so a
      # longer list makes the URL too long.
      LOOKUP_SIZE = 50
      # The characters of a CELEX number: `32011R1227`, `31959D0817(02)`,
      # `31961D0410P0747`.
      CELEX = %r{[0-9A-Z()/]+}
      # The wait before retry n (0-based) doubles from this: 15, 30, 60,
      # 120 s. CELLAR can answer 502/504 for a minute or more.
      FIRST_WAIT = 15
      RETRY_CODES = Relaton::Shareable.deep_freeze(%w[429 500 502 503 504])
      NET_ERRORS = [
        SocketError, Errno::EINVAL, Errno::ECONNRESET, Errno::ECONNREFUSED,
        Errno::ETIMEDOUT, EOFError, Net::HTTPBadResponse,
        Net::HTTPHeaderSyntaxError, Net::ProtocolError, Net::OpenTimeout,
        Net::ReadTimeout, OpenSSL::SSL::SSLError
      ].freeze

      # The scope of a query: a triple pattern on `?w` that ends with ` ;`,
      # and a FILTER (or nothing).
      Scope = Struct.new(:pattern, :filter, :what, :works)

      # Joins the `<language>|<title>` pairs of `?titles` (one per language
      # expression, the language as CELLAR's authority code: `ENG`, `BUL`, …).
      # It must be ASCII: Virtuoso turns a non-ASCII character of the query
      # text into `?` (the titles it returns are UTF-8 as stored).
      TITLE_SEP = "~|~".freeze

      # `%<scope>s`, `%<filter>s`, `%<limit>d` and `%<offset>d` are filled per
      # page.
      QUERY = <<~SPARQL.freeze
        PREFIX cdm: <http://publications.europa.eu/ontology/cdm#>
        PREFIX xsd: <http://www.w3.org/2001/XMLSchema#>
        PREFIX skos: <http://www.w3.org/2004/02/skos/core#>
        SELECT ?celex
          (SAMPLE(?eli_) AS ?eli)
          (SAMPLE(?date_) AS ?date)
          (GROUP_CONCAT(DISTINCT STR(?force_); separator=" ") AS ?force)
          (SAMPLE(?inforce_) AS ?inforce)
          (GROUP_CONCAT(DISTINCT CONCAT(STRAFTER(STR(?tlang_), "language/"), "|", STR(?title_)); separator="#{TITLE_SEP}") AS ?titles)
          (GROUP_CONCAT(DISTINCT CONCAT(STR(?author_), "|", COALESCE(STR(?alabel), "")); separator="\\n") AS ?authors)
          (GROUP_CONCAT(DISTINCT ?repeals_; separator=" ") AS ?repeals)
          (GROUP_CONCAT(DISTINCT ?amends_; separator=" ") AS ?amends)
        WHERE {
          ?w cdm:resource_legal_id_sector "3"^^xsd:string ;
             %<scope>s
             cdm:resource_legal_type ?t ;
             cdm:resource_legal_id_celex ?celex .
          FILTER(?t IN ("R"^^xsd:string, "L"^^xsd:string, "D"^^xsd:string))
          %<filter>s
          OPTIONAL { ?w cdm:resource_legal_eli ?eli_ }
          OPTIONAL { ?w cdm:work_date_document ?date_ }
          OPTIONAL { ?w <http://publications.europa.eu/ontology/cdm#resource_legal_date_entry-into-force> ?force_ }
          OPTIONAL { ?w <http://publications.europa.eu/ontology/cdm#resource_legal_in-force> ?inforce_ }
          OPTIONAL { ?w cdm:work_created_by_agent ?author_ .
                     OPTIONAL { ?author_ skos:prefLabel ?alabel FILTER(LANG(?alabel) = "en") } }
          OPTIONAL { ?w cdm:resource_legal_repeals_resource_legal/cdm:resource_legal_id_celex ?repeals_ }
          OPTIONAL { ?w cdm:resource_legal_amends_resource_legal/cdm:resource_legal_id_celex ?amends_ }
          OPTIONAL { ?e cdm:expression_belongs_to_work ?w ;
                        cdm:expression_uses_language ?tlang_ ;
                        cdm:expression_title ?title_ }
        }
        GROUP BY ?celex
        ORDER BY ?celex
        LIMIT %<limit>d OFFSET %<offset>d
      SPARQL

      # The works of one scope, for #each_scoped to check that it read them
      # all.
      COUNT_QUERY = <<~SPARQL.freeze
        PREFIX cdm: <http://publications.europa.eu/ontology/cdm#>
        PREFIX xsd: <http://www.w3.org/2001/XMLSchema#>
        SELECT (COUNT(DISTINCT ?celex) AS ?n) WHERE {
          ?w cdm:resource_legal_id_sector "3"^^xsd:string ;
             %<scope>s
             cdm:resource_legal_type ?t ;
             cdm:resource_legal_id_celex ?celex .
          FILTER(?t IN ("R"^^xsd:string, "L"^^xsd:string, "D"^^xsd:string))
          %<filter>s
        }
      SPARQL

      # The CELLAR time a work last changed. The name is written as a full
      # IRI, as every name outside the `cdm:` prefix is here.
      MODIFIED = "<http://publications.europa.eu/ontology/cdm/cmr#lastModificationDate>".freeze

      #
      # Each row of one year, page by page (see #each_scoped).
      #
      # @param year [Integer]
      # @yieldparam binding [Hash{String=>Hash}] one SPARQL result row
      #
      def each_row(year, &block)
        each_scoped year_scope(year), &block
      end

      #
      # Each row of a work CELLAR changed at or after a time, page by page
      # (see #each_scoped).
      #
      # @param since [Time]
      # @yieldparam binding [Hash{String=>Hash}] one SPARQL result row
      #
      def each_modified_row(since, &block)
        each_scoped modified_scope(since), &block
      end

      #
      # Each row of the works with the given CELEX numbers.
      #
      # A COUNT cannot check these rows: an incomplete replica gives a count
      # and rows that agree. So the numbers not found yet are asked for
      # again, up to LOOKUP_ATTEMPTS times, and the rows of all attempts are
      # kept. A number that no attempt finds gives no row. No row is yielded
      # before the last request ends.
      #
      # @param celexes [Array<String>] CELEX numbers, such as `32011R1227`
      # @yieldparam binding [Hash{String=>Hash}] one SPARQL result row
      # @raise [ArgumentError] when a value is not a CELEX number
      # @raise [Relaton::RequestError] when a request fails
      #
      def each_celex_row(celexes, &)
        found = {}
        LOOKUP_ATTEMPTS.times do
          missing = celexes - found.keys
          break if missing.empty?

          missing.each_slice(LOOKUP_SIZE) do |slice|
            found.merge! by_celex(page(celex_scope(slice), 0))
          end
        end
        found.sort.to_h.each_value(&)
      end

      #
      # Each row of one scope, after every page of it is read.
      #
      # CELLAR answers from replicas of different ages, and Virtuoso can
      # answer a page short with HTTP 200 (a query timeout, a server row
      # cap). So the works read are checked against a COUNT of the scope. On
      # a mismatch the count and the pages are read again, and the largest
      # count stays the expected number: a smaller one is from an older
      # replica. The rows of all attempts are kept by CELEX, a later row in
      # place of an earlier one, and the check passes when the kept works
      # are equal in number to the largest count.
      #
      # After the last attempt, more kept works than the largest count are
      # yielded with a warning if one attempt read exactly that count: an old
      # replica can still give a work that CELLAR deleted. No row is yielded
      # before the check ends.
      #
      # @param scope [Scope]
      # @yieldparam binding [Hash{String=>Hash}] one SPARQL result row
      # @raise [Relaton::RequestError] when the check does not pass in
      #   SCOPE_ATTEMPTS attempts
      #
      def each_scoped(scope, &)
        read_scope(scope).sort.to_h.each_value(&)
      end

      # @param scope [Scope]
      # @return [Integer] the works of one scope
      def count(scope)
        rows = request fill(COUNT_QUERY, scope), "#{scope.what} count"
        rows.dig(0, "n", "value").to_i
      end

      # @param scope [Scope]
      # @return [Array<Hash>] the result bindings of one page
      def page(scope, offset)
        query = fill(QUERY, scope, limit: ROWS, offset: offset)
        request query, "#{scope.what} offset #{offset}"
      end

      # @return [Scope] the works of one year
      def year_scope(year)
        Scope.new(%(cdm:resource_legal_year "#{Integer(year)}"^^xsd:gYear ;), "",
                  "year #{year}", "for year #{year}")
      end

      # @param since [Time]
      # @return [Scope] the works changed at or after `since`
      def modified_scope(since)
        stamp = since.utc.strftime("%Y-%m-%dT%H:%M:%SZ")
        Scope.new("#{MODIFIED} ?modified ;",
                  %(FILTER(?modified >= "#{stamp}"^^xsd:dateTime)),
                  "changes since #{stamp}", "changed since #{stamp}")
      end

      # @param celexes [Array<String>]
      # @return [Scope] the works with these CELEX numbers
      # @raise [ArgumentError] when a value is not a CELEX number
      def celex_scope(celexes)
        invalid = celexes.grep_v(/\A#{CELEX}\z/o)
        raise ArgumentError, "Not a CELEX number: #{invalid}" if invalid.any?

        values = celexes.map { |celex| %("#{celex}"^^xsd:string) }.join(" ")
        what = "#{celexes.size} CELEX numbers"
        Scope.new("", "VALUES ?celex { #{values} }", what, "of #{what}")
      end

      #
      # One request. A throttle, a server error or a transport error is
      # retried with a growing wait; any other answer, an answer Virtuoso
      # marks incomplete, or a request that keeps failing, raises
      # `Relaton::RequestError`: a partial crawl would publish a partial
      # index.
      #
      # @return [Array<Hash>] the result bindings
      #
      def request(query, what) # rubocop:disable Metrics/MethodLength
        uri = query_uri(query)
        ATTEMPTS.times do |n|
          pacer.wait
          resp, failure = attempt uri
          return bindings(resp, what) if resp&.code == "200"
          if resp && !RETRY_CODES.include?(resp.code)
            raise Relaton::RequestError, "CELLAR HTTP #{resp.code} for #{what}"
          end

          break if n == ATTEMPTS - 1

          Util.warn "CELLAR #{failure || "HTTP #{resp.code}"}, " \
                    "retry #{n + 1} of #{ATTEMPTS - 1}"
          sleep FIRST_WAIT * (2**n)
        end
        raise Relaton::RequestError,
              "CELLAR keeps failing for #{what} after #{ATTEMPTS} attempts"
      end

      private

      def read_scope(scope)
        expected = 0
        kept = {}
        sizes = Array.new(SCOPE_ATTEMPTS) do |n|
          expected = [expected, count(scope)].max
          rows = read_pages(scope)
          return kept if kept.merge!(rows).size == expected

          warn_retry read_message(scope, kept, expected), n
          rows.size
        end
        keep_extra scope, kept, expected, sizes
      end

      def read_pages(scope)
        rows = []
        (0..).step(ROWS) do |offset|
          found = page(scope, offset)
          rows.concat found
          break if found.size < ROWS
        end
        by_celex rows
      end

      def by_celex(rows)
        rows.to_h { |row| [row.dig("celex", "value"), row] }
      end

      def read_message(scope, kept, expected)
        "CELLAR gave #{kept.size} of #{expected} works #{scope.works}"
      end

      def warn_retry(message, attempt)
        return if attempt == SCOPE_ATTEMPTS - 1

        Util.warn "#{message}, retry #{attempt + 1} of #{SCOPE_ATTEMPTS - 1}"
      end

      def keep_extra(scope, kept, expected, sizes)
        message = read_message(scope, kept, expected)
        unless kept.size > expected && sizes.include?(expected)
          raise Relaton::RequestError, message
        end

        Util.warn "#{message}, kept all #{kept.size}"
        kept
      end

      def fill(query, scope, **page)
        format(query, scope: scope.pattern, filter: scope.filter, **page)
      end

      # Virtuoso sends `X-SQL-State` with a 200 when it cut the answer
      # short (an anytime query that hit its timeout).
      def bindings(resp, what)
        if resp["x-sql-state"]
          raise Relaton::RequestError,
                "CELLAR answer incomplete for #{what}: " \
                "#{resp['x-sql-state']} #{resp['x-sql-message']}".strip
        end

        Relaton::Json.parse_external(resp.body).dig("results", "bindings") || []
      end

      def attempt(uri)
        [http_get(uri), nil]
      rescue *NET_ERRORS => e
        [nil, "#{e.class}: #{e.message}"]
      end

      def query_uri(query)
        uri = URI URL
        uri.query = URI.encode_www_form(query: query)
        uri
      end

      def http_get(uri)
        Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                                            open_timeout: 30, read_timeout: 180) do |http|
          http.get uri.request_uri, "Accept" => "application/sparql-results+json"
        end
      end

      def pacer
        @pacer ||= Core::Pacer.new(gap: GAP)
      end
    end
  end
end
