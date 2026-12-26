require "net/http"

module Relaton
  module Aami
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
        # Fetch an AAMI standard.
        #
        # @param ref [String, Pubid::Aami::Identifier] `AAMI TIR97:2019`, `ANSI/AAMI/ISO 14117:2019`
        # @param year [String, nil]
        # @param _opts [Hash]
        # @return [Relaton::Aami::ItemData, nil]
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
        # The query as a `Pubid::Aami` identifier. A parsed pubid comes from
        # `Relaton::Db` and is not mutated; the year, when one is given, is
        # folded in through a hash copy.
        #
        # @return [Pubid::Aami::Identifier, nil]
        #
        def parse_ref(ref, year)
          pubid = if identifier_class && ref.is_a?(identifier_class)
                    ref
                  else
                    parse_text ref.to_s.strip
                  end
          return pubid unless pubid && year

          pubid.class.from_hash pubid.to_hash.merge("year" => year.to_s)
        end

        # The flavor's identifier class, or nil while `Pubid::Aami` is absent:
        # naming the constant in an `is_a?` would itself raise.
        #
        # @return [Class, nil]
        def identifier_class
          ::Pubid::Aami::Identifier if defined?(::Pubid::Aami)
        end

        # A reference the grammar cannot read answers no pubid, and so does one
        # read by no grammar at all: `Pubid::Aami` lands separately
        # (relaton/relaton#951), and until it does the missing constant would
        # otherwise reach the caller as a `NameError`. `Processor#cache_pubid`
        # names the reason on the same reference.
        def parse_text(text)
          ::Pubid::Aami::Identifier.parse text
        rescue ::Pubid::Errors::Error, ArgumentError, NameError
          nil
        end

        #
        # The index row for a query: the newest edition among its matches.
        #
        # `Index::Type#search` narrows to the number bucket and selects with
        # pubid's subset match `query === row`, so an undated reference matches
        # every edition. The highest edition year wins, then the file name
        # (the index sort is not stable).
        #
        # @param pubid [Pubid::Aami::Identifier]
        # @return [Hash, nil]
        #
        def best_match(pubid)
          index.search(pubid).max_by do |row|
            [row[:id].year.to_i, row[:file]]
          end
        end

        # @param file [String] the row's path in the data repo
        # @return [Relaton::Aami::ItemData, nil] nil when the file is missing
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
          Relaton::Index.find_or_create(:aami, pages_url: PAGES_URL,
                                              pubid_class: ::Pubid::Aami::Identifier)
        end
      end
    end
  end
end
