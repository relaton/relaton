require "net/http"

module Relaton
  module Niso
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
        # Fetch a NISO publication, including the joint ANSI/NISO designations
        # NISO deposits under the same Crossref prefix.
        #
        # @param ref [String, Pubid::Niso::Identifier, Pubid::Ansi::Identifier]
        #   `NISO RP-30-2020`, `NISO RP-2005-02`, `NISO TR-06-2017`, or
        #   `ANSI/NISO Z39.88-2004 (R2010)`
        # @param year [String, nil]
        # @param _opts [Hash]
        # @return [Relaton::Niso::ItemData, nil]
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

        #
        # The query as a pubid identifier. A NISO reference parses as
        # `Pubid::Niso`; a joint ANSI/NISO one parses as `Pubid::Ansi`, the
        # flavor ANSI hands it to as co-publisher. A parsed pubid comes from
        # `Relaton::Db` and is not mutated.
        #
        # @return [Pubid::Niso::Identifier, Pubid::Ansi::Identifier, nil]
        #
        def parse_ref(ref, year)
          pubid = if ref.is_a?(::Pubid::Niso::Identifier) ||
              ref.is_a?(::Pubid::Ansi::Identifier)
                    ref
                  else
                    parse_text ref.to_s.strip
                  end
          return pubid unless pubid && year

          pubid.class.from_hash pubid.to_hash.merge("year" => year.to_s)
        end

        def parse_text(text)
          ::Pubid::Niso::Identifier.parse text
        rescue ::Pubid::Errors::Error, ArgumentError
          parse_joint text
        end

        def parse_joint(text)
          return unless text.start_with? "ANSI/NISO"

          id = ::Pubid::Ansi::Identifier.parse text
          id if id.copublishers.map(&:to_s).include?("NISO")
        rescue ::Pubid::Errors::Error, ArgumentError
          nil
        end

        #
        # The index row for a query: the newest edition among its matches.
        #
        # `Index::Type#search` narrows to the number bucket and selects with
        # pubid's subset match `query === row`, so a query that omits the year
        # or affirmation mark matches every edition. The highest publication
        # year wins, then the file name (the index sort is not stable).
        #
        # @param pubid [Pubid::Niso::Identifier, Pubid::Ansi::Identifier]
        # @return [Hash, nil]
        #
        def best_match(pubid)
          index.search(pubid).max_by do |r|
            [r[:id].date&.year.to_i, r[:file]]
          end
        end

        # @param file [String] the row's path in the data repo
        # @return [Relaton::Niso::ItemData, nil] nil when the file is missing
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
          (item.docidentifier.detect(&:primary) || item.docidentifier.first)&.content
        end

        def index
          Relaton::Index.find_or_create(
            :niso, pages_url: PAGES_URL, pubid_class: ::Pubid::Identifier
          )
        end
      end
    end
  end
end
