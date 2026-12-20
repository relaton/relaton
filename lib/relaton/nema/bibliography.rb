# frozen_string_literal: true

require "net/http"

module Relaton
  module Nema
    module Bibliography
      # Transport failures of the document fetch. They become
      # `Relaton::RequestError`, the one class `Relaton::Db#net_retry` retries.
      NET_ERRORS = [
        SocketError, Errno::EINVAL, Errno::ECONNRESET, Errno::ECONNREFUSED,
        Errno::ETIMEDOUT, EOFError, Net::HTTPBadResponse,
        Net::HTTPHeaderSyntaxError, Net::ProtocolError, Net::OpenTimeout,
        Net::ReadTimeout, OpenSSL::SSL::SSLError
      ].freeze

      class << self
        #
        # Fetch a NEMA publication.
        #
        # @param ref [String, Pubid::Nema::Identifier] `NEMA MG 10070-2026`,
        #   `ANSI NEMA MW 01000-2025`, `ANSI/NEMA C78.377-2017 (R2024)`,
        #   `ANSI/ASHRAE/NEMA Standard 201-2016 (RA2020)`
        # @param year [String, nil]
        # @param _opts [Hash]
        # @return [Relaton::Nema::ItemData, nil]
        #
        def get(ref, year = nil, _opts = {})
          Util.info "Fetching from Relaton repository ...", key: ref.to_s
          pubid = parse_ref ref, year
          return not_found(ref) unless pubid

          row = best_match pubid
          item = row && fetch_doc(row[:file])
          return not_found(ref) unless item

          Util.info "Found: `#{primary_id item}`", key: ref.to_s
          item
        end

        private

        def not_found(ref)
          Util.info "Not found.", key: ref.to_s
          nil
        end

        # The query as a Pubid::Nema identifier; a parsed pubid comes from
        # `Relaton::Db` and is not mutated.
        #
        # @return [Pubid::Nema::Identifier, nil]
        #
        def parse_ref(ref, year)
          pubid = if ref.is_a?(::Pubid::Nema::Identifier)
                    ref
                  else
                    parse_text ref.to_s.strip
                  end
          return pubid unless pubid && year

          pubid.class.from_hash pubid.to_hash.merge("year" => year.to_s)
        end

        def parse_text(text)
          ::Pubid::Nema::Identifier.parse text
        rescue ::Pubid::Errors::Error, ArgumentError
          nil
        end

        # The index row for a query: the newest edition among its matches.
        # `Index::Type#search` selects with pubid's subset match
        # `query === row`, so a query that omits the year matches every
        # edition; the highest publication year wins, then the file name.
        #
        # @param pubid [Pubid::Nema::Identifier]
        # @return [Hash, nil]
        #
        def best_match(pubid)
          index.search(pubid).max_by do |r|
            [r[:id].year.to_i, r[:file]]
          end
        end

        # @param file [String] the row's path in the data repo
        # @return [Relaton::Nema::ItemData, nil] nil when the file is missing
        def fetch_doc(file)
          uri = URI("#{ENDPOINT}#{file}")
          resp = Net::HTTP.get_response uri
          return if resp.code == "404"
          unless resp.code == "200"
            raise Relaton::RequestError,
                  "Could not access #{uri}: HTTP #{resp.code}"
          end

          Item.from_yaml(resp.body).tap { |i| i.fetched = Date.today.to_s }
        rescue *NET_ERRORS => e
          raise Relaton::RequestError, "Could not access #{uri}: #{e.message}"
        end

        def primary_id(item)
          (item.docidentifier.detect(&:primary) ||
            item.docidentifier.first)&.content
        end

        def index
          Relaton::Index.find_or_create(
            :nema, pages_url: PAGES_URL,
                   pubid_class: ::Pubid::Nema::Identifier
          )
        end
      end
    end
  end
end
