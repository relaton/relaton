require "net/http"
require "uri"
require "openssl"
require "zlib"
require "json"
require_relative "../version"

module Relaton
  class Db
    #
    # The api.relaton.org tier of a `Db` fetch (relaton#535): local cache,
    # then this, then the flavor's own `get`.
    #
    # It reads `GET <api_host>/v3/documents/<key>` as Relaton YAML, where the
    # key is one percent-encoded path segment. Every answer it cannot give
    # with certainty is nil, and `Db#fetch_doc` then asks the flavor: a plain
    # 404, any non-404 failure status, a transport failure, and a body the
    # flavor cannot read. A 404 that carries the dataset horizon
    # (`X-Relaton-Negative`, relaton-api-js#354) is a `Negative` answer, and
    # `Db#api_answer` decides whether the flavor is skipped (relaton#990).
    # Nothing here raises, and nothing here touches the cache: `Db` stores
    # the answer as it stores a flavor's, with its ETag, and revalidates a
    # stale row with that ETag.
    #
    # A reference in a remote namespace (a DOI, relaton#910) is asked for by
    # the key the shared cache holds it under — `Core::Processor#remote_key`,
    # agreed with the server — so every spelling of one identity reaches one
    # entry, whether or not the flavor's pubid can key that spelling.
    #
    # The cache's own markers are read, and none of them is a miss:
    # `X-Relaton-Cache: negative` (a 404 the upstream gave, cached for
    # seconds), `X-Relaton-Cache: stale` (a 200 the upstream could not
    # confirm just now) and a 503 with `Retry-After` (the upstream is down).
    # A remote negative is never cached here: it carries no horizon, so it
    # stays a plain miss and the flavor answers. A dataset-horizon negative
    # is the opposite kind of answer: it is the dataset's own miss, and an
    # authoritative one is cached by `Db#api_answer` as the flavor's
    # not-found for the flavor's own lifetime.
    module ApiResolver
      ACCEPT = "application/yaml".freeze
      # The header the API marks its cache's answers with (`negative`,
      # `stale`); absent for a fresh one.
      CACHE_HEADER = "X-Relaton-Cache".freeze
      # The dataset horizon a 404 carries (relaton-api-js#354): the verdict
      # (`authoritative` | `provisional`), the flavor that answered, and the
      # dataset generation (`last_modified`, `indexed_at`).
      NEGATIVE_HEADER = "X-Relaton-Negative".freeze
      FLAVOR_HEADER = "X-Relaton-Flavor".freeze
      LAST_MODIFIED_HEADER = "X-Relaton-Dataset-Last-Modified".freeze
      INDEXED_AT_HEADER = "X-Relaton-Dataset-Indexed-At".freeze
      # The most queries one POST /v3/documents/batch request may carry
      # (relaton-api-js BatchDocumentsRequestSchema).
      BATCH_MAX = 100
      # The transport failures that mean "ask the flavor" (the list of
      # `Index::ShardSource::NET_ERRORS`; not required from there, so that
      # `require "relaton/db"` opens no partial `Relaton::Index`).
      NET_ERRORS = [
        SocketError, Timeout::Error, IOError, SystemCallError,
        OpenSSL::SSL::SSLError, Net::HTTPBadResponse,
        Net::HTTPHeaderSyntaxError, Net::ProtocolError, Zlib::Error
      ].freeze

      #
      # What the API answered. `item` is the document of a 200, with its
      # `etag`; `not_modified` is a 304 to a revalidation, whose `etag` is
      # the one sent (the cached document is still the API's). `negative` is
      # a 404 that carried the dataset horizon (relaton-api-js#354), nil
      # otherwise.
      #
      Answer = Data.define(:item, :etag, :not_modified, :negative) do
        def initialize(item: nil, etag: nil, not_modified: false, negative: nil)
          super
        end
      end

      # A 404 the API labelled with its dataset horizon (relaton-api-js#354):
      # the key is absent from the dataset generation `last_modified` /
      # `indexed_at` describe. `authoritative` means the key is dated and its
      # edition year predates the dataset's last modification — the dataset's
      # holdings for that year are complete; `provisional` means the dataset
      # may not have ingested the document yet. Whether a miss is *final* is
      # the caller's decision (`Db#api_answer`).
      #
      Negative = Data.define(:flavor, :last_modified, :indexed_at, :authoritative) do
        def authoritative?
          authoritative
        end
      end

      module_function

      #
      # @param processor [Relaton::Core::Processor] the routed flavor
      # @param key [Pubid::Identifier, String] the query's cache key, or the
      #   reference itself when the flavor's pubid gives none; the API is
      #   asked for the flavor's remote key of it, else for its rendering
      # @param etag [String, nil] the ETag of a stale cached answer: sent as
      #   `If-None-Match`, so an unchanged document answers 304 with no body.
      #   The ETag is of the YAML representation, and the cache holds XML,
      #   so it is the header value as received, never computed here.
      # @return [Answer, nil] nil: ask the flavor
      #
      def fetch(processor, key, etag: nil)
        ref = processor.remote_key(key.to_s) || key.to_s
        rsp = get(ref, etag) or return
        return Answer.new(etag: etag, not_modified: true) if rsp.code == "304"

        if rsp.code == "404"
          negative = negative_of(rsp)
          return Answer.new(negative: negative) if negative

          return
        end

        item = read(processor, rsp.body, ref) or return
        stale_answer rsp, ref
        Answer.new(item: item, etag: rsp["ETag"])
      end

      # @return [Net::HTTPResponse, nil] a 200, a 304 to a revalidation, or a
      #   404 that carries the dataset horizon; else nil
      def get(ref, etag = nil)
        host = Db.configuration.api_host.chomp("/")
        return backing_off_info(host, ref) if backing_off?(host)

        uri = URI("#{host}/v3/documents/#{escape(ref)}")
        rsp = request(uri, etag)
        if rsp.code == "200" || (etag && rsp.code == "304") || negative_of(rsp)
          return rsp
        end

        info answer_description(rsp), ref
        backoff! host, rsp["Retry-After"] if rsp.code == "503"
        nil
      rescue *NET_ERRORS => e
        info "#{e.class}: #{e.message}", ref
        nil
      end

      #
      # Many lookups in one request: `POST <host>/v3/documents/batch`, at
      # most BATCH_MAX queries, each answered from the stored model in YAML
      # (the representation `read` parses for a single GET). Every failure
      # that makes a single GET a miss makes the batch nil (a transport
      # failure, a non-200 answer, an unreadable or out-of-order body, or a
      # backoff in force), and the caller then answers those queries from
      # the flavors, as `Db#fetch_doc` does: nothing raises and nothing
      # touches the cache.
      #
      # @param queries [Array<String>] 1..BATCH_MAX query keys, as GET asks
      #   them (the flavor's remote key of the cache key, else the key)
      # @return [Array<Hash>, nil] the results in request order, each
      #   `{"query", "status", "content", ...}`; nil: ask the flavors
      #
      def batch(queries)
        return [] if queries.empty?
        return if queries.length > BATCH_MAX

        host = Db.configuration.api_host.chomp("/")
        return backing_off_batch(host, queries) if backing_off?(host)

        rsp = batch_request(host, queries)
        rsp && batch_results(rsp, queries)
      end

      def backing_off_batch(host, queries)
        backing_off_info(host, batch_label(queries))
        nil
      end

      # @return [Net::HTTPResponse, nil] a 200 answer, else nil
      def batch_request(host, queries)
        uri = URI("#{host}/v3/documents/batch")
        timeout = Db.configuration.api_timeout
        rsp = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                              open_timeout: timeout,
                              read_timeout: timeout) do |http|
          http.request(batch_post(uri, queries))
        end
        return rsp if rsp.code == "200"

        info "HTTP #{rsp.code} for a batch of #{queries.length} queries", \
             batch_label(queries)
        backoff! host, rsp["Retry-After"] if rsp.code == "503"
        nil
      rescue *NET_ERRORS => e
        info "#{e.class}: #{e.message}", batch_label(queries)
        nil
      end

      def batch_post(uri, queries)
        post = Net::HTTP::Post.new(uri.request_uri)
        post["Accept"] = ACCEPT
        post["Content-Type"] = "application/json"
        post["User-Agent"] = "relaton/#{Relaton::VERSION}"
        post.body = JSON.generate(queries: queries, format: "yaml")
        post
      end

      # The results in request order, or nil when the body is not a batch
      # answer for exactly these queries: a result aligned to another query
      # would be checked against the wrong identity.
      def batch_results(rsp, queries)
        body = JSON.parse(rsp.body.to_s)
        results = body.is_a?(Hash) ? body["results"] : nil
        unless batch_results_match?(results, queries)
          info "unreadable batch answer", batch_label(queries)
          return
        end

        results
      rescue JSON::ParserError => e
        info "unreadable answer (#{e.class}: #{e.message})",
             batch_label(queries)
        nil
      end

      def batch_results_match?(results, queries)
        results.is_a?(Array) && results.length == queries.length &&
          results.each_with_index.all? do |result, index|
            result.is_a?(Hash) && result["query"] == queries[index]
          end
      end

      def batch_label(queries)
        "batch of #{queries.length} queries"
      end

      # other answer. The remote cache's own negative (`X-Relaton-Cache:
      # negative`) carries no `X-Relaton-Negative` header: the dataset is not
      # what answered, so it stays a plain miss and the flavor answers.
      #
      # @return [Negative, nil]
      def negative_of(rsp)
        return unless rsp.code == "404"

        verdict = rsp[NEGATIVE_HEADER]&.strip&.downcase
        return unless verdict == "authoritative" || verdict == "provisional"

        Negative.new(
          flavor: rsp[FLAVOR_HEADER],
          last_modified: rsp[LAST_MODIFIED_HEADER],
          indexed_at: rsp[INDEXED_AT_HEADER],
          authoritative: verdict == "authoritative",
        )
      end

      def request(uri, etag = nil)
        timeout = Db.configuration.api_timeout
        headers = { "Accept" => ACCEPT,
                    "User-Agent" => "relaton/#{Relaton::VERSION}" }
        headers["If-None-Match"] = etag if etag
        Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                            open_timeout: timeout,
                                            read_timeout: timeout) do |http|
          http.get(uri.request_uri, headers)
        end
      end

      # The API's body is data: a body the flavor's YAML model rejects, or
      # one that is not a document (`--- []` reads as an Array), is a miss,
      # whatever the model raises for it.
      def read(processor, body, ref)
        item = processor.from_yaml body
        return item if item.is_a?(Relaton::Bib::ItemData)

        info "answer is not a document (#{item.class})", ref
        nil
      rescue StandardError => e
        info "unreadable answer (#{e.class}: #{e.message})", ref
        nil
      end

      # One path segment: `/` and `:` are escaped, a space is `%20`.
      def escape(ref)
        URI.encode_www_form_component(ref).gsub("+", "%20")
      end

      # Why an answer is not a document, in the API's own terms: a 404 its
      # cache holds as a negative is not the same event as an upstream that
      # is down (a 503 with `Retry-After`), and the log says which.
      def answer_description(rsp)
        case rsp[CACHE_HEADER]&.downcase
        when "negative" then "no entry (a cached negative, HTTP #{rsp.code})"
        when "stale" then "HTTP #{rsp.code} for a stale entry"
        else "HTTP #{rsp.code}"
        end
      end

      # A 200 the API could not confirm with its upstream just now is still
      # the document it holds (relaton#910): it answers, and the warning says
      # it may be older than the upstream's current state. `Db` stores it as
      # any API answer, with its ETag, so the next revalidation of the row
      # asks the API again.
      def stale_answer(rsp, ref)
        return unless rsp[CACHE_HEADER]&.downcase == "stale"

        Util.warn "api.relaton.org: answered a stale entry; asking the flavor " \
                  "later may give a newer document", key: ref
      end

      # This Ractor's `Retry-After` deadlines, per API host (docs/ractor.md):
      # a module ivar raises Ractor::IsolationError in a worker, so the memo
      # is a Context slot. The clock is monotonic, so a wall-clock change
      # cannot shorten or extend a backoff.
      BACKOFF = :api_backoff

      # @return [Boolean] true while the last 503's `Retry-After` stands: the
      #   API tier is skipped, and the flavor answers
      def backing_off?(host)
        deadline = Relaton::Context.current.fetch(BACKOFF) { {} }[host]
        return false unless deadline
        return true if deadline > Process.clock_gettime(Process::CLOCK_MONOTONIC)

        Relaton::Context.current.fetch(BACKOFF) { {} }.delete(host)
        false
      end

      # Remember the seconds the API asked us to wait before asking again. A
      # 503 means its upstream is down; asking again on the next fetch would
      # spend a request and a timeout on the same answer.
      def backoff!(host, retry_after)
        seconds = Float(retry_after) rescue nil
        return unless seconds&.positive?

        Relaton::Context.current.fetch(BACKOFF) {}
                 .store(host, Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds)
      end

      def backing_off_info(host, ref)
        info "backing off after HTTP 503 (Retry-After of #{host})", ref
        nil
      end

      # Drop this Ractor's backoff deadlines (the spec seam).
      def reset_backoff!
        Relaton::Context.current.reset(BACKOFF)
      end

      def info(reason, ref)
        Util.info "api.relaton.org: #{reason}; asking the flavor", key: ref
      end
    end
  end
end
