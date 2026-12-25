require "net/http"
require "uri"
require "openssl"
require "zlib"
require_relative "../version"

module Relaton
  class Db
    #
    # The api.relaton.org tier of a `Db` fetch (relaton#535): local cache,
    # then this, then the flavor's own `get`.
    #
    # It reads `GET <api_host>/v3/documents/<key>` as Relaton YAML, where the
    # key is one percent-encoded path segment. The API is not authoritative
    # while its coverage is verified per flavor, so every answer it cannot
    # give with certainty is nil, and `Db#fetch_doc` then asks the flavor:
    # a 404, any other status, a transport failure, and a body the flavor
    # cannot read. Nothing here raises, and nothing here touches the cache:
    # `Db` stores the answer as it stores a flavor's, with its ETag, and
    # revalidates a stale row with that ETag.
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
    # A negative is never cached here: a local `not_found` row is always the
    # flavor's own answer, with the flavor's own lifetime.
    module ApiResolver
      ACCEPT = "application/yaml".freeze
      # The header the API marks its cache's answers with (`negative`,
      # `stale`); absent for a fresh one.
      CACHE_HEADER = "X-Relaton-Cache".freeze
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
      # the one sent (the cached document is still the API's).
      #
      Answer = Data.define(:item, :etag, :not_modified) do
        def initialize(item: nil, etag: nil, not_modified: false)
          super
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

        item = read(processor, rsp.body, ref) or return
        stale_answer rsp, ref
        Answer.new(item: item, etag: rsp["ETag"])
      end

      # @return [Net::HTTPResponse, nil] a 200, or a 304 to a revalidation;
      #   else nil
      def get(ref, etag = nil)
        host = Db.configuration.api_host.chomp("/")
        return backing_off_info(host, ref) if backing_off?(host)

        uri = URI("#{host}/v3/documents/#{escape(ref)}")
        rsp = request(uri, etag)
        if rsp.code == "200" || (etag && rsp.code == "304")
          return rsp
        end

        info answer_description(rsp), ref
        backoff! host, rsp["Retry-After"] if rsp.code == "503"
        nil
      rescue *NET_ERRORS => e
        info "#{e.class}: #{e.message}", ref
        nil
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
