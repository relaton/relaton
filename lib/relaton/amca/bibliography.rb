require "net/http"

module Relaton
  module Amca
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
        # Fetch an AMCA document.
        #
        # @param ref [String, Pubid::Amca::Identifier] `AMCA Standard 803-26`,
        #   `ANSI/AMCA Standard 208-18`, `AMCA Publication 200-95 (R2011)`
        # @param year [String, nil]
        # @param _opts [Hash]
        # @return [Relaton::Amca::ItemData, nil]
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
        # The query as a `Pubid::Amca` identifier. A parsed pubid comes from
        # `Relaton::Db` and is not mutated; the year, when one is given, is
        # folded in through a hash copy.
        #
        # @return [Pubid::Amca::Identifier, nil]
        #
        def parse_ref(ref, year)
          pubid = if ref.is_a?(::Pubid::Amca::Identifier)
                    ref
                  else
                    parse_text ref.to_s.strip
                  end
          return pubid unless pubid && year

          pubid.class.from_hash pubid.to_hash.merge("year" => year.to_s)
        end

        def parse_text(text)
          ::Pubid::Amca::Identifier.parse text
        rescue ::Pubid::Errors::Error, ArgumentError
          nil
        end

        #
        # The index row for a query: the newest edition among its matches.
        #
        # `Index::Type#search` narrows to the number bucket and selects with
        # pubid's subset match `query === row`, so an undated reference matches
        # every edition. An AMCA year is two digits in the identifier
        # (`208-18`), so the edition year is expanded to four digits by the
        # flavor's own `Designation#year` before the rows compare: the highest
        # year wins, then the file name (the index sort is not stable).
        #
        # @param pubid [Pubid::Amca::Identifier]
        # @return [Hash, nil]
        #
        def best_match(pubid)
          index.search(pubid).max_by do |row|
            [Relaton::Amca::Designation.for(row[:id].to_s).year.to_i, row[:file]]
          end
        end

        # @param file [String] the row's path in the data repo
        # @return [Relaton::Amca::ItemData, nil] nil when the file is missing
        def fetch_doc(file)
          uri = URI("#{ENDPOINT}#{file}")
          resp = Net::HTTP.get_response uri
          return if resp.code == "404"
          unless resp.code == "200"
            raise Relaton::RequestError,
                  "Could not access #{uri}: HTTP #{resp.code}"
          end

          Item.from_yaml(resp.body).tap { |item| item.fetched = Date.today.to_s }
        rescue *NET_ERRORS => e
          raise Relaton::RequestError, "Could not access #{uri}: #{e.message}"
        end

        def primary_id(item)
          (item.docidentifier.detect(&:primary) || item.docidentifier.first)&.content
        end

        def index
          Relaton::Index.find_or_create(:amca, pages_url: PAGES_URL,
                                                pubid_class: ::Pubid::Amca::Identifier)
        end
      end
    end
  end
end
