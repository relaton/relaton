# frozen_string_literal: true

module Relaton::Bsi
  # Class methods for search ISO standards.
  class Bibliography
    # pubid identifier types referenced when navigating the parsed
    # object graph. The unified pubid namespaces them under the plural
    # Identifiers; released pubid-bsi 1.15 renamed that to the module
    # Pubid::Bsi::Identifier — resolve whichever the bundle carries
    Ids = if Pubid::Bsi.const_defined?(:Identifiers)
            ::Pubid::Bsi::Identifiers
          else
            ::Pubid::Bsi::Identifier
          end

    class << self
      # @param ref [String] the printed reference
      # @return [Relaton::Bsi::HitCollection]
      def search(ref, year = nil)
        # A pubid from Relaton::Db (relaton#205) prints "Expert Commentary".
        code = ref.sub(/^BSI\s/, "").sub(/ExComm|Expert commentary/i, "Ex")
        HitCollection.search(code, year)
      rescue SocketError, Timeout::Error, Errno::EINVAL, Errno::ECONNRESET,
             EOFError, Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError,
             Net::ProtocolError, Algolia::AlgoliaUnreachableHostError => e
        raise Relaton::RequestError, e.message
      end

      #
      # @param ref [String, Pubid::Bsi::Identifier] the BSI standard reference
      #   to look up, or its parse from Relaton::Db (relaton#205)
      # @param year [String] the year the standard was published (optional)
      # @param opts [Hash] options
      # @option opts [Boolean] :all_parts if all-parts reference is required
      # @option opts [Boolean] :no_year if last published document is required
      #
      # @return [String] Relaton XML serialisation of reference
      def get(ref, year = nil, opts = {})
        query = ref.is_a?(String) ? parse(ref) : ref
        year ||= year_of(query)
        ret = bib_get(ref.to_s, year, opts, query)
        return nil if ret.nil?

        ret = ret.to_most_recent_reference unless year || opts[:keep_year]
        ret
      end

      # Parse a BSI reference with pubid. An unrecognized reference raises;
      # like ISO and 3GPP we let it propagate -- relaton-cli rescues
      # Pubid::Errors::Error and renders "... is not a recognized standards
      # identifier". A catalogue hit code is a different case: `Hit#pubid`
      # rescues, because one odd Algolia row must not abort the search.
      # @param [String] ref the reference
      # @return [Pubid::Bsi::Identifier]
      # @raise [Pubid::Errors::ParseError]
      def parse(ref)
        ::Pubid::Bsi::Identifier.parse(ref)
      end

      # Publication year of a reference's base document.
      # @param [String] ref the reference
      # @return [String, nil]
      def publication_year(ref)
        year_of parse(ref)
      end

      # Whether a query and a candidate hit denote the same BSI document, at the
      # fuzziness the hit filter asks for. Built entirely on pubid: `base_document`
      # peels supplements/wrappers, `matches?` compares ignoring the publication
      # date, and the `Amendment`/`Corrigendum` `#supplement_type`, `#number` and
      # `#year` supply the amendment type, number and year.
      #
      # @param query [Pubid::Bsi::Identifier]
      # @param hit   [Pubid::Bsi::Identifier]
      # @param skip_rest [Boolean] ignore the free-text suffix (ExComm / Flex version)
      # @param drop_amd  [Boolean] reduce the hit to its base document before
      #   matching, so a query for the base document matches a catalogue entry
      #   that only exists in amended form (the returned id is de-amended too)
      # @return [Boolean]
      def same_reference?(query, hit, skip_rest: false, drop_amd: false)
        hit = hit.base_document if drop_amd

        base_match?(query, hit) &&
          same_supplement?(supplement_of(query), supplement_of(hit)) &&
          (skip_rest || rest_marker(query) == rest_marker(hit))
      end

      private

      # The year of the dated document at the root of a reference. pubid holds
      # an adopted standard (`BS EN ISO 8848:2021`) in `base`, so its
      # `base_document.year` is nil; `#root` reaches the dated document for
      # every form, on the pubid before that change and after it.
      # @param id [Pubid::Bsi::Identifier, nil]
      # @return [String, nil]
      def year_of(id)
        id&.root&.year&.to_s
      end

      # Same base document, ignoring the publication date. `:month` is excluded
      # alongside `:date` because Flex identifiers store the month separately, so
      # `exclude(:date)` alone leaves them unequal.
      #
      # The reaffirmation year is excluded too when the query names none: since
      # pubid 2.0.97 (pubid#912) the `(R2002)` of `BS 381C SET:1996 (R2002)` is
      # an attribute of the base document, identity-bearing in `matches?`, so a
      # plain query for the document would find nothing in a catalogue that
      # lists only the reaffirmed row (relaton#938). A query that names a
      # reaffirmation keeps it in the comparison, so `(R2002)` does not match
      # `(R2012)`. The exclusion is a no-op on a pubid that models no
      # reaffirmation (`exclude` ignores a name the class does not have).
      def base_match?(query, hit)
        ignore = %i[date month]
        ignore << :reaffirmation_year unless reaffirmed?(query)
        query.base_document.matches?(hit.base_document, ignore: ignore)
      end

      # Whether a reference carries a reaffirmation year. Read off the canonical
      # `to_hash` (String keys) rather than the accessor, so this also runs on
      # a pubid that models no reaffirmation at all (before 2.0.97 there is no
      # such attribute to ask).
      #
      # @param [Pubid::Bsi::Identifier] id
      # @return [Boolean]
      def reaffirmed?(id)
        id.base_document.to_hash.key?("reaffirmation_year")
      end

      # The `Amendment`/`Corrigendum` supplement of a reference, if any — peeling
      # an Expert-commentary wrapper first. Both supplements expose
      # `#supplement_type`, `#number` and `#year`.
      def supplement_of(id)
        while id.is_a?(Ids::ExpertCommentary)
          inner = id.base
          break if inner.nil? || inner.equal?(id)

          id = inner
        end
        return nil unless id.respond_to?(:identifiers) && id.identifiers

        id.identifiers.find { |i| i.respond_to?(:supplement_type) }
      end

      # Same supplement, with the amendment year treated as optional when the
      # query omits it (a query for "…+A2" matches a hit for "…+A2:2020").
      def same_supplement?(query_supp, hit_supp)
        return hit_supp.nil? if query_supp.nil?
        return false if hit_supp.nil?

        query_supp.supplement_type == hit_supp.supplement_type &&
          supplement_number(query_supp) == supplement_number(hit_supp) &&
          (supplement_year(query_supp).nil? ||
            supplement_year(query_supp) == supplement_year(hit_supp))
      end

      # The number and the year of a supplement. pubid removes the
      # `#supplement_number` / `#supplement_year` aliases and stores the values
      # in `#number` / `#year`. An older pubid still answers the aliases and
      # leaves `#number` / `#year` nil, so the alias wins while it exists.
      # TODO: read `#number` / `#year` directly once pubid `main` has no alias.
      def supplement_number(supp)
        supp.respond_to?(:supplement_number) ? supp.supplement_number : supp.number
      end

      def supplement_year(supp)
        supp.respond_to?(:supplement_year) ? supp.supplement_year : supp.year
      end

      # Canonical marker for the free-text suffix pubid parses into a typed
      # wrapper (so an `ExComm` query matches an `Expert Commentary` hit).
      def rest_marker(id)
        return :expert_commentary if id.is_a?(Ids::ExpertCommentary)
        return :"flex_#{id.edition}" if id.is_a?(Ids::Flex) && id.edition

        nil
      end

      def fetch_ref_err(_code, year, missed_years)
        unless missed_years.empty?
          Util.info "There was no match for `#{year}`, though there " \
                    "were matches found for `#{missed_years.join('`, `')}`."
        end
        nil
      end

      #
      # Search for a BSI standard.
      #
      # @param [String] ref the BSI standard reference to look up
      # @param [Pubid::Bsi::Identifier] query the parsed reference
      #
      # @return [Relaton::Bsi::HitCollection] a collection of hits
      #
      def search_filter(ref, query)
        Util.info "Fetching from shop.bsigroup.com ...", key: ref
        search(ref).filter_hits!(query)
      end

      # Sort through the results, and return the first result that matches the
      # code and matches the year (if provided), and which has a title.
      # If no match, returns any years which caused mismatch, for error reporting.
      def results_filter(result, year)
        missed_years = []
        result.each do |r|
          # The hit's own parse: a kept hit always parsed, and its base
          # document's year is the same after a `drop_amd` rewrite.
          pyear = year_of r.pubid
          return { ret: r.item } if (!year || year == pyear) && r.item

          # A catalogue code can carry no year at all (BSI prints
          # `BS EN ISO 13485 Expert Commentary` without one, relaton-bsi#22):
          # the reference is what the reader can look up, not an empty year.
          missed_years << (pyear || r.hit[:code])
        end
        { years: missed_years }
      end

      def bib_get(ref, year, _opts, query)
        result = search_filter(ref, query) || return
        ret = results_filter(result, year)
        if ret[:ret]
          Util.info "Found: `#{ret[:ret].docidentifier.first&.content}`", key: ref
          ret[:ret]
        else
          Util.info "Not found", key: ref
          fetch_ref_err(ref, year, ret[:years])
        end
      end
    end
  end
end
