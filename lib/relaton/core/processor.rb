require_relative "../context"

module Relaton
  module Core
    class Processor
      # @rerurn [Symbol]
      attr_reader :short

      # @return [String]
      attr_reader :prefix, :idtype

      # @return [Regexp]
      attr_reader :defaultprefix

      # @return [Array<String>]
      attr_reader :datasets

      # Global document-ID prefixes this flavor owns, e.g. BSI => %w[BS BSI DD …].
      # The source of truth is **pubid**: a flavor sets @pubid_flavor to its Pubid
      # module name (e.g. :Iso) in #initialize, and the prefixes are read from
      # `Pubid::<Flavor>.prefixes` — the SDO's own leading identifier tokens,
      # including non-obvious ones (BSI `DD`) and joint forms (`ISO/IEC`). Flavors
      # with no pubid backing fall back to the single canonical @prefix. Loaded
      # lazily (pubid is only required on first call) and memoized. Feeds the
      # global prefix register (Relaton.prefix_flavor). (relaton-db#103)
      #
      # @return [Array<String>]
      def prefixes
        @prefixes ||= if @pubid_flavor
                        require "pubid"
                        ::Pubid.const_get(@pubid_flavor).prefixes
                      else
                        Array(prefix)
                      end
      end

      # The pubid identifier class `Relaton::Db` keys its cache with. Read from
      # @pubid_identifier, else @pubid_flavor. @pubid_identifier exists so a
      # flavor can key its cache with pubid without also sourcing #prefixes
      # from pubid. Nil for a processor with neither: `Db` then keys its cache
      # with the legacy string key.
      #
      # @return [Class, nil]
      def pubid_class
        flavor = @pubid_identifier || @pubid_flavor
        return unless flavor

        require "pubid"
        @pubid_class ||= ::Pubid.const_get(flavor)::Identifier
      end

      # The files this flavor's runtime path (`get`, `from_xml`, `from_yaml`,
      # `grammar_hash`, `cache_key`, `remove_index_file`) requires lazily.
      # `Relaton.prepare!` requires them in the main Ractor before any worker
      # spawns: a non-main Ractor must never load gem code (docs/ractor.md).
      #
      # The default is the flavor's own top-level file, which is exactly what
      # those methods require first: every processor's `@short` is its gem path
      # with `_` for `/` (`:relaton_iso` → `relaton/iso`). A flavor whose
      # runtime path requires more overrides this and appends the extra files;
      # a flavor that only crawls on that path leaves them out, so `prepare!`
      # stays as cheap as the fetch it prepares.
      #
      # @return [Array<String>]
      def runtime_requires
        [short.to_s.sub(/\Arelaton_/, "relaton/")]
      end

      # Whether the flavor's identifiers print without a publisher token
      # (OGC `19-025r1`, 3GPP `TS 23.207:REL-18/18.0.0`). Routing then takes
      # an exact parse by the flavor although no prefix of it claims the
      # reference (Registry#route).
      #
      # @return [Boolean]
      def bare_identifiers?
        false
      end

      # Parse a query reference into a pubid. A flavor that normalizes a
      # reference before it parses overrides this. A reference the flavor's
      # grammar cannot read gives no pubid (relaton#235): `get` then
      # receives the String and normalizes it itself, and the query is not
      # keyed - the same reading as a flavor's own miss.
      #
      # The parse is memoized per identifier class (relaton#633): it is pure,
      # and one compile re-reads the same reference many times, so the key
      # path must not re-run a parslet parse per access (the plateau v5
      # campaign measured the MatchData/string churn). The map is bounded
      # FIFO, mutex-guarded (Db serves lookups from a workers pool), and
      # caches misses too. Memoized instances are shared: the key path never
      # mutates a parsed identifier (`fold_year` and `to_all_parts` copy),
      # and an override of this method keeps its own behaviour.
      #
      # The memo is Ractor context (Relaton::Context, docs/ractor.md): a
      # non-main Ractor cannot touch a class-level hash or mutex, so every
      # Ractor keeps its own.
      #
      # @param ref [String]
      # @return [Pubid::Identifier, nil]
      def cache_pubid(ref)
        klass = pubid_class
        return nil unless klass

        Core::Processor.cached_pubid(klass, ref)
      end

      # The bounded memo behind .cache_pubid: `[identifier class, reference]`
      # → parsed identifier or nil. Insertion order is the eviction order;
      # the limit covers a compile's reference working set with headroom.
      MEMO_LIMIT = 2000

      class << self
        # This Ractor's memo state: `{ mutex:, entries: }`.
        def pubid_memo
          Relaton::Context.current.fetch(:pubid_memo) do
            { mutex: Mutex.new, entries: {} }
          end
        end

        def cached_pubid(klass, ref)
          memo = pubid_memo
          entries = memo[:entries]
          key = [klass, ref]
          hit = nil
          present = memo[:mutex].synchronize do
            hit = entries[key]
            entries.key?(key)
          end
          # Copy on handout (relaton#636): the memo stores one parse per
          # [class, reference], and callers may mutate the identifier
          # they receive (validity, extent, typed_stage). Handing out
          # the memoized instance let one caller's mutation poison
          # every later hit of the same reference.
          return hit.dup if present

          parsed =
            begin
              klass.parse(ref)
            rescue ArgumentError, ::Pubid::Errors::Error
              # relaton-bib carries the log facade; core specs load without it.
require_relative "../bib"
              Relaton::Bib::Util.info "does not parse as this flavor's pubid; " \
                                      "passing the reference to the flavor as " \
                                      "written", "relaton-db", key: ref
              nil
            end
          memo[:mutex].synchronize do
            entries.shift while entries.size >= MEMO_LIMIT
            entries[key] = parsed
          end
          parsed&.dup
        end
      end

      # The reference as `get` receives it and the cache keys it (relaton#205):
      # the parse routing already made, else the flavor's own. Nil when the
      # flavor gives no pubid: `get` then receives the String, and the query
      # is not cached. A flavor overrides this when an option keeps a query
      # out of the cache and away from the pubid (CCSDS format).
      #
      # @param ref [String]
      # @param opts [Hash]
      # @param parsed [Pubid::Identifier, nil] routing's parse, of this
      #   flavor's class
      # @return [Pubid::Identifier, nil]
      def query_pubid(ref, _opts = {}, parsed = nil)
        pubid = parsed || cache_pubid(ref)
        # A flavor that reads an unparseable reference as a miss (IANA,
        # IEEE) gives nil or the raw String: no pubid then. The nil test comes
        # first: without a pubid class, pubid may not be loaded.
        pubid if !pubid.nil? && pubid.is_a?(::Pubid::Identifier)
      end

      # The publishers of a co-published identifier after the lead, in the
      # order the parsed pubid holds them: the printed order (pubid#472).
      # Relaton::Db asks their flavors when the lead's catalog has no record
      # (relaton#205). A flavor whose pubid keeps them elsewhere overrides
      # this (IEEE).
      #
      # @param pubid [Pubid::Identifier] the query pubid (#query_pubid)
      # @return [Array<String>] publisher abbreviations, e.g. `["IEC"]`
      def copublishers(pubid)
        pubid = pubid.identifiers.first if pubid.all_parts?
        return [] unless pubid.respond_to?(:copublishers)

        Array(pubid.copublishers).map(&:to_s)
      end

      # Set the year on a parsed pubid, where the flavor's `get` applies it. The
      # default sets the identifier's own year. A flavor whose `get` applies
      # the year elsewhere overrides this (see #fold_year_on_root).
      #
      # @param pubid [Pubid::Identifier]
      # @param year [String, Integer]
      # @return [Pubid::Identifier]
      def fold_year(pubid, year)
        pubid.class.from_hash pubid.to_hash.merge("year" => year.to_s)
      end

      # Set the year on the document the identifier names (`#root`): the base
      # document of a supplement, the adopted document of an adoption. For a
      # flavor whose `get` applies the year there (ISO, CEN, BSI).
      #
      # @param pubid [Pubid::Identifier]
      # @param year [String, Integer]
      # @return [Pubid::Identifier]
      def fold_year_on_root(pubid, year)
        copy = pubid.class.from_hash pubid.to_hash
        copy.root.date = ::Pubid::Components::Date.new(year: year.to_s)
        copy
      end

      # A copy of `pubid` with each given component the parse leaves nil, for
      # #item_cache_key. `pubid` itself when there is nothing to add.
      #
      # @param pubid [Pubid::Identifier]
      # @param values [Hash{Symbol => String, nil}]
      # @return [Pubid::Identifier]
      def with_components(pubid, **values)
        values = values.select { |attr, value| value && pubid.public_send(attr).nil? }
        return pubid if values.empty?

        copy = pubid.class.from_hash pubid.to_hash
        values.each { |attr, value| copy.public_send "#{attr}=", value }
        copy
      end

      # The cache key for a query: the parsed pubid with the `year` and
      # `all_parts` options folded in. The publication date range is not part
      # of the identity, so it never enters the key.
      #
      # @param ref [String]
      # @param year [String, Integer, nil]
      # @param opts [Hash]
      # @param parsed [Pubid::Identifier, nil] the reference as already parsed
      #   with this flavor's class (#query_pubid); parsed here otherwise
      # @return [Pubid::Identifier, nil] never the given object itself when a
      #   year or all-parts is folded in: those fold on copies
      def cache_key(ref, year, opts, parsed = nil)
        pubid = query_pubid(ref, opts, parsed) or return

        pubid = fold_year(pubid, year) if year
        pubid = pubid.to_all_parts if opts[:all_parts] && !pubid.all_parts?
        pubid
      end

      # The cache key of a fetched document: its primary docidentifier as
      # parsed (`pubid`), plus the components that docid omits by design and
      # the item keeps elsewhere. A flavor whose printed docid drops the
      # edition (IHO `B-12`, ECMA `ECMA-262`) overrides this, or every
      # edition gets one key and one cache file (relaton#408). The same set
      # as relaton-cli's `MachineIndex::REFINABLE_KEYS`.
      #
      # @param pubid [Pubid::Identifier] the docid's parse; not mutated
      # @param _item [Relaton::Bib::ItemData] the fetched document
      # @return [Pubid::Identifier]
      def item_cache_key(pubid, _item)
        pubid
      end

      # Whether an API answer to +key+ can pass `Db#api_identity?`: true
      # unless this flavor's `item_cache_key` may add a component to the
      # answer's key that the query key does not state. A flavor that adds
      # such components (IHO and ECMA add the edition from the answer, ECMA
      # also its volume) answers false for a query key without them, and
      # `Db#api_answer` declines the API tier instead of making a request
      # whose answer the identity check discards (relaton#1011).
      #
      # @param _key [Pubid::Identifier] the query's cache key
      # @return [Boolean]
      def api_identity_possible?(_key)
        true
      end

      # The canonical key of a reference in a remote namespace the shared
      # cache serves (relaton#910), or nil when this flavor's references are
      # not in one. api.relaton.org holds one entry per remote identity
      # however the caller spelled it, and this is the key agreement: the API
      # tier asks for this key and checks an answer against it, so a
      # reference the flavor's pubid cannot key (`http://dx.doi.org/…`, a DOI
      # with its URL's query, one printed in another case) still reaches the
      # entry every other spelling of it reaches. A remote flavor overrides
      # it (`Relaton::Doi::Processor`); an ordinary flavor's references are
      # dataset keys, asked for as the flavor spells them.
      #
      # @param ref [String] the reference, a docid or a cache key
      # @return [String, nil] `<namespace>:<identifier>`
      def remote_key(_ref)
        nil
      end

      # The code a URN reference names, when the flavor reads URNs (IEC),
      # and nil for any other reference. `Db#fetch` rewrites a URN to its
      # code before fetching; `Db#fetch_many` sends the code references to
      # the batch endpoint and keeps a URN on the per-reference path
      # (relaton#1008).
      #
      # @param _urn [String]
      # @return [Array<String>, nil] the code and the language, or nil
      def urn_to_code(_urn)
        nil
      end

      # Whether the flavor's `get` reads the publication date range
      # (`opts[:publication_date_before]` / `:publication_date_after`): it
      # selects among editions and filters the fetched document's relations,
      # dates and status by the range. The API holds one document per key and
      # cannot answer a range, so `Db#api_answer` asks it under a range only
      # for a flavor that ignores it. The ISO-family flavors override this.
      #
      # @return [Boolean]
      def filters_date_range?
        false
      end

      # Whether the canonical API dataset is the authority for this flavor's
      # identifiers (relaton#990): an authoritative API negative — a 404
      # whose dataset horizon says the key's edition year is covered
      # (relaton-api-js#354) — then answers the fetch as nil without asking
      # the flavor's own source, and the not-found row is cached. A flavor
      # opts in only when its dataset is complete for the identifiers it
      # owns; GB is the first. Provisional misses, an API without the
      # horizon headers and every flavor that has not opted in keep the
      # flavor fallback.
      #
      # @return [Boolean]
      def authoritative_negative?
        false
      end

      def initialize
        raise "This is an abstract class!"
      end

      def get(_code, _date, _opts)
        raise "This is an abstract class!"
      end

      def fetch_data(_source, _opts)
        raise "This is an abstract class!"
      end

      def from_xml(_xml)
        raise "This is an abstract class!"
      end

      def from_yaml(_hash)
        raise "This is an abstract class!"
      end

      def grammar_hash
        raise "This is an abstract class!"
      end

      # Retuns default number of workers. Should be overraded by childred classes if need.
      #
      # @return [Integer] nuber of wokrers
      def threads
        10
      end
    end
  end
end
