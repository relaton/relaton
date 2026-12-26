# frozen_string_literal: true

module Relaton
  module Cen
    # Class methods for search Cenelec standards.
    class Bibliography
      class << self
        # @param ref [String] the printed reference
        # @return [Relaton::Cen::HitCollection]
        def search(ref, year = nil)
          HitCollection.new(ref, year).search
        rescue Relaton::Core::HttpError, Net::ReadTimeout => e
          raise Relaton::RequestError, e.message
        end

        #
        # Parses a printed CEN/CENELEC reference.
        #
        # Deliberately does NOT rescue. An unrecognized query reference must
        # raise, so that relaton-cli can print `"…" is not a recognized
        # standards identifier`; returning nil would make "malformed" look like
        # "not found". Only the DATA side rescues — see `Hit#pubid`, which
        # drops a catalogue code the grammar cannot read (`prEN 13306 rev`).
        #
        # @param ref [String] a printed reference, e.g. "EN 285:2015+A1"
        #
        # @return [Pubid::CenCenelec::Identifier]
        # @raise [Pubid::Errors::ParseError]
        #
        def parse(ref)
          ::Pubid::CenCenelec::Identifier.parse ref
        end

        #
        # @param ref [String, Pubid::CenCenelec::Identifier] the CEN standard
        #   reference to look up, or its parse from Relaton::Db (relaton#205)
        # @param year [String] the year the standard was published (optional)
        # @param opts [Hash] options
        # @option opts [Boolean] :keep_year don't upate reference
        #
        # @return [Relaton::Cen::ItemData, nil]
        #
        def get(ref, year = nil, opts = {})
          # An empty string is no reference, not a malformed one, so it stays a
          # plain nil rather than a parse failure. Mirrors the guard
          # HitCollection#search already carries.
          return if ref.nil? || (ref.is_a?(String) && ref.strip.empty?)

          query = ref.is_a?(String) ? parse(ref) : ref
          # The pubid says whether all parts are asked for (relaton-cen#12):
          # the option folds into it, as Relaton::Iec's and Core::Processor's
          # cache key do. The caller's pubid is not mutated.
          query = query.to_all_parts if opts[:all_parts] && !query.all_parts?
          year ||= publication_year query

          bib_get query.to_s, year, opts, query
        end

        private

        #
        # The year of the document the reference names: the base document's
        # year for a supplement, and the adopted document's year for an adopted
        # norm (an `AdoptedEuropeanNorm` carries no year of its own, so `#root`
        # is the accessor that answers for every form).
        #
        # @param id [Pubid::CenCenelec::Identifier]
        #
        # @return [String, nil]
        #
        def publication_year(id)
          id.root.year&.to_s
        end

        # A component is absent from a reference when excluding it changes
        # nothing. This replaces the old capture-group tests, and works for the
        # forms that hold the component on a nested identifier (an adopted norm
        # keeps its part on the adopted ISO document).
        #
        # @return [Boolean]
        def absent?(id, *keys)
          id.exclude(*keys) == id
        end

        def fetch_ref_err(ref, year, missed_years)
          unless missed_years.empty?
            Util.info "There was no match for `#{year}`, though there " \
                      "were matches found for `#{missed_years.join('`, `')}`.",
                      key: ref
          end
          nil
        end

        #
        # Selects the portal hits that denote the same document as the query.
        #
        # The search text is the reference as printed (the caller's String, or
        # the print of a pubid from Relaton::Db) — that is search-engine input,
        # not identifier parsing — while the SELECTION is pubid's. A hit whose
        # code the grammar cannot read is dropped rather than aborting the
        # search.
        #
        # The selection is pubid's subset match `query === hit.pubid`. A part,
        # a year or a supplement year that the query omits matches any value.
        # pubid declares the CEN `type`, `stage` and `typed_stage` strict, so
        # `EN 1325` matches neither `prEN 1325` nor `CEN/TS 1325`. The class
        # must be identical, so a base reference never answers with its own
        # amendment's record, and a supplement reference never answers with
        # its base document.
        #
        # @param ref [String] the printed reference, as the portal form wants it
        # @param query [Pubid::CenCenelec::Identifier]
        #
        # @return [Relaton::Cen::HitCollection]
        #
        def search_filter(ref, query)
          search(ref).select! { |hit| hit.pubid && query === hit.pubid }
        end

        # Sort through the results from Isobib, fetching them three at a time,
        # and return the first result that matches the code,
        # matches the year (if provided), and which # has a title (amendments do not).
        # Only expects the first page of results to be populated.
        # If no match, returns any years which caused mismatch, for error reporting
        def isobib_results_filter(result, year)
          missed_years = []
          result.each do |r|
            pyear = r.pubid && publication_year(r.pubid)
            if !year || year == pyear
              ret = r.item
              return { ret: ret } if ret
            end

            missed_years << pyear
          end
          { years: missed_years }
        end

        def bib_get(ref, year, opts, query) # rubocop:disable Metrics/MethodLength
          key = year && absent?(query, :year) ? "#{ref}:#{year}" : ref
          Util.info "Fetching from standards.cencenelec.eu ...", key: key
          return all_parts_get(query, year, key) if query.all_parts?

          result = search_filter(ref, query)
          ret = isobib_results_filter(result, year)
          if ret[:ret]
            bib = year || opts[:keep_year] ? ret[:ret] : ret[:ret].to_most_recent_reference
            Util.info "Found: `#{bib.docidentifier.first&.content}`", key: key
            bib
          else
            Util.info "Not found.", key: key
            fetch_ref_err(ref, year, ret[:years])
          end
        end

        #
        # All parts of the document family (relaton-cen#12), as Relaton::Iec
        # answers it: the portal is searched on the family text (part, subpart
        # and year dropped), the all-parts query selects every part of it (a
        # part, subpart or year the query omits is a wildcard for pubid's `===`)
        # and the collection builds the series record.
        #
        # @param query [Pubid::AllPartsIdentifier] the all-parts query
        # @param year [String, nil] the year the query names
        # @param key [String] the log key
        # @return [Relaton::Cen::ItemData, nil]
        def all_parts_get(query, year, key)
          result = search_filter all_parts_search_ref(query), query
          bib = result.to_all_parts year
          if bib
            Util.info "Found: `#{bib.docidentifier.first&.content}`", key: key
            bib
          else
            Util.info "Not found.", key: key
            fetch_ref_err query.to_s, year, []
          end
        end

        # The text the portal search form takes for an all-parts query: the
        # family without its part, subpart or year, e.g. `EN 1090`.
        #
        # @param query [Pubid::AllPartsIdentifier]
        # @return [String]
        def all_parts_search_ref(query)
          query.root.exclude(:part, :subpart, :year).to_s
        end
      end
    end
  end
end
