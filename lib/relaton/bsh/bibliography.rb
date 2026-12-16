require "net/http"

module Relaton
  module Bsh
    # Retrieval front-end for the BSH flavor. Parses a reference with
    # Pubid::Bsh, looks it up in the `relaton-data-bsh` index, fetches the
    # matching YAML record, and deserializes it into a Relaton::Bsh::Item.
    module Bibliography
      ENDPOINT = "https://raw.githubusercontent.com/metanorma/relaton-data-bsh/main/".freeze

      class << self
        # Search for a BSH publication by its identifier.
        #
        # @param text [String, Pubid::Bsh::Identifier] the BSH reference
        #   (e.g. "BSH 20061")
        # @param _year [String, nil] unused (BSH ids carry no edition year)
        # @param _opts [Hash] options (unused)
        # @return [Relaton::Bsh::Item, nil]
        def search(text, _year = nil, _opts = {})
          pubid = pubid_for(text) or return
          Util.info "Fetching from Relaton repository ...", key: pubid.to_s
          row = index.search(pubid).first
          unless row
            Util.info "Not found.", key: pubid.to_s
            return
          end

          uri = URI("#{ENDPOINT}#{row[:file]}")
          resp = Net::HTTP.get_response uri
          unless resp.code == "200"
            raise Relaton::RequestError, "Could not access #{uri}: HTTP #{resp.code}"
          end

          item = Relaton::Bsh::Item.from_yaml resp.body
          Util.info "Found: `#{item.docidentifier.first&.content}`", key: pubid.to_s
          item.tap { |i| i.fetched = Date.today.to_s }
        rescue SocketError, Errno::EINVAL, Errno::ECONNRESET, EOFError,
               Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError,
               Net::ProtocolError, Net::ReadTimeout, OpenSSL::SSL::SSLError,
               Errno::ETIMEDOUT => e
          raise Relaton::RequestError, "Could not access #{uri}: #{e.message}"
        end

        def get(ref, year = nil, opts = {})
          search(ref, year, opts)
        end

        private

        # Coerce a reference to a Pubid::Bsh identifier. A non-canonical
        # string is a graceful miss (logged, returns nil) rather than a
        # raised parse error.
        def pubid_for(text)
          return text unless text.is_a?(String)

          ::Pubid::Bsh.parse(text)
        rescue StandardError
          Util.info "Not found.", key: text
          nil
        end

        def index
          Relaton::Index.find_or_create(
            :bsh,
            url: "#{ENDPOINT}#{INDEXFILE}.zip",
            file: "#{INDEXFILE}.yaml",
            pubid_class: ::Pubid::Bsh::Identifier,
          )
        end
      end
    end
  end
end
