require_relative "../core/escape"
require "yeptris"
require_relative "../core/http_agent"
require_relative "../context"

module Relaton
  module Doi
    module Crossref
      extend self

      USER_AGENT = "Relaton::Doi (https://www.relaton.org/guides/doi/; mailto:open.source@ribose.com)".freeze

      #
      # Get a document by DOI from the CrossRef API.
      #
      # @param [String, Pubid::Doi::Identifier] doi The DOI.
      #
      # @return [RelatonBib::BibliographicItem, RelatonIetf::IetfBibliographicItem,
      #   RelatonBipm::BipmBibliographicItem, RelatonIeee::IeeeBibliographicItem,
      #   RelatonNist::NistBibliographicItem] The bibitem.
      #
      def get(doi)
        key = doi.to_s
        Util.info "Fetching from search.crossref.org ...", key: key
        message = get_by_id doi_of(doi)
        if message
          Util.info "Found: `#{message['DOI']}`", key: key
          Parser.parse message
        else
          Util.info "Not found.", key: key
          nil
        end
      end

      #
      # @see Relaton::Doi.doi_of
      #
      def doi_of(doi)
        Doi.doi_of(doi)
      end

      #
      # Get a document by DOI from the CrossRef API.
      #
      # @param [String] id The DOI.
      #
      # @return [Hash] The document.
      #
      def get_by_id(id) # rubocop:disable Metrics/AbcSize,Metrics/MethodLength
        n = 0
        url = "https://api.crossref.org/works/#{Relaton::Core::Escape.escape(id)}"
        loop do
          resp = agent.get url
          work = Relaton::Json.parse_external resp.body
          return work["message"] if work["status"] == "ok"

          if n > 1
            raise Relaton::RequestError, "Crossref error: #{resp.body}"
          end

          n += 1
          sleep backoff(resp.response, n)
        rescue Relaton::Core::HttpError => e
          return nil if e.response_code == "404"

          if n > 1
            raise Relaton::RequestError, "Crossref error: #{e.page&.body || e.message}"
          end

          n += 1
          sleep backoff(e.page&.response, n)
        end
      end

      #
      # Seconds to wait before retry n. Crossref sends X-Rate-Limit-Interval as
      # "1s", but a throttled response can carry no rate-limit headers at all —
      # the 429s seen here had only Date/Content-Length/Connection. Without the
      # floor that degenerates to `sleep 0`, i.e. hammering the endpoint that
      # just asked us to slow down.
      #
      # @param [Hash, nil] headers The response headers.
      # @param [Integer] num The attempt number.
      #
      # @return [Integer] Delay in seconds, at least 1.
      #
      def backoff(headers, num)
        interval = headers.to_h["x-rate-limit-interval"].to_s[/\d+/].to_i
        [interval, 1].max * num
      end

      OPEN_TIMEOUT = 15
      READ_TIMEOUT = 60

      # This Ractor's agent (docs/ractor.md): a module ivar raises
      # Ractor::IsolationError in a worker, so the memo is a Context slot.
      #
      # @return [Relaton::Core::HttpAgent]
      def agent
        Relaton::Context.current.fetch(:doi_crossref_agent) do
          Relaton::Core::HttpAgent.new do |a|
            a.user_agent = USER_AGENT
            a.open_timeout = OPEN_TIMEOUT
            a.read_timeout = READ_TIMEOUT
          end
        end
      end

      # Drop this Ractor's agent (the spec seam).
      def reset_agent!
        Relaton::Context.current.reset(:doi_crossref_agent)
      end
    end
  end
end
