require "net/http"
require_relative "hit"

module Relaton
  module Ogc
    # GET with the 10 s timeouts the OGC lookups used: Net::HTTP, not Faraday,
    # whose class state is not Ractor-safe (relaton#902).
    def self.http_get(url)
      uri = URI(url)
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                      open_timeout: 10, read_timeout: 10) do |http|
        http.get(uri.request_uri)
      end
    end
  end
end

module Relaton
  module Ogc
    class HitCollection < Core::HitCollection
      ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-ogc/v2/".freeze

      # @return [self]
      def find
        return self if ref.nil? || ref.to_s.empty?

        row = best_match ref
        return self unless row

        url = "#{ENDPOINT}#{row[:file]}"
        resp = Ogc.http_get(url)
        return self unless resp.code == "200"

        item = Item.from_yaml resp.body
        item.fetched = Date.today.to_s
        hit = Hit.new({ code: item.docidentifier[0]&.content, file: row[:file] }, self)
        hit.instance_variable_set(:@item, item)
        @array = [hit]
        self
      end

      # @return [Relaton::Index::Type]
      #
      # The machine index on the Pages site (relaton#206, the W3C pilot's
      # contract): a parsed query reads only its own shard. A Pages failure
      # raises `Relaton::RequestError`; the whole-index zip on the same site
      # serves only the retry on a miss.
      #
      def index
        @index ||= Relaton::Index.find_or_create(
          :ogc, pages_url: PAGES_URL, pubid_class: ::Pubid::Ogc::Identifier
        )
      end

      private

      #
      # Find the index row for a reference, latest revision first.
      #
      # Passing the pubid to `Index::Type#search` is what enables the binary
      # search on `id.root.number` — with the plain string this used to pass,
      # the whole index is scanned however the index was built. Selection is
      # `Type#search`'s default with no block — pubid's asymmetric subset match
      # (`Pubid::SubsetMatch`): the reference on the left, the row on the right,
      # and a component it omits matches any
      # value. `revision` is OGC's only optional component, so a
      # bare `OGC 12-128` still finds the `r19` row, while `OGC 12-128r19`
      # reaches only its own. `year` is always stated — the bsearch key is the
      # `<nnn>` field alone, so one bucket holds every year that reused the
      # number (`05-007` and `17-007` share bucket `007`).
      #
      # @param ref [String, Pubid::Ogc::Identifier]
      # @return [Hash, nil]
      #
      # The substring-scan fallback this used to take when parsing failed is
      # gone with the rescue. It was the same conflation the convention
      # rejects: an unparseable string matched a SUBSTRING of the rendered
      # ids, so an ambiguous reference silently resolved to whichever row
      # sorted first, instead of telling the caller the reference is not an
      # identifier. ecma, w3c and xsf never had one.
      def best_match(ref)
        pubid = parse_ref ref
        rows = index.search(pubid)
        rows.max_by { |r| [revision_key(r[:id].revision), r[:file]] }
      end

      #
      # Order key for an OGC revision suffix.
      #
      # Revisions are `r<n>` with optional letter suffixes (`r3a`, `r12a`) plus
      # the odd `a` and `c1`, so the number must be compared as an integer:
      # `r2` beats `r14` as text but is the older document. The token itself
      # breaks the tie, so `r3a` sorts above `r3` and a repeated lookup returns
      # the same row (the index sort is not stable). An absent revision sorts
      # below every present one.
      #
      # Highest revision is the newest published document in 105 of the 106
      # multi-revision documents in the index, scored against each document's
      # own `date[0].at`; the previous `min_by` on the rendered id matched 1.
      #
      # @param revision [String, nil]
      # @return [Array]
      #
      def revision_key(revision)
        [revision.to_s[/\d+/].to_i, revision.to_s]
      end

      #
      # Parse a user reference into a `Pubid::Ogc::Identifier`, or nil.
      #
      # `Pubid::Ogc` takes the `OGC ` publisher token as optional and
      # lowercases the revision, so `OGC 19-025r1`, `19-025r1`, `11-038R2` and
      # the revision-less `16-079` all parse without normalization here.
      #
      # @param ref [String, Pubid::Ogc::Identifier] a pubid is returned as it is
      # @return [Pubid::Ogc::Identifier, nil]
      #
      # An unrecognized reference **raises**; like ISO, ETSI and 3GPP we let it
      # propagate. relaton-cli rescues `Pubid::Errors::Error` and renders
      # `"..." is not a recognized standards identifier`
      # (`lib/relaton/cli/command.rb`), and `Db#fetch`
      # logs it through the `StandardError` arm at `lib/relaton/db.rb:122`.
      # Rescuing here would collapse "this identifier is malformed" into "no
      # such document", leaving a caller unable to tell them apart.
      def parse_ref(ref)
        return ref unless ref.is_a?(String)

        ::Pubid::Ogc::Identifier.parse ref.strip
      end
    end
  end
end
