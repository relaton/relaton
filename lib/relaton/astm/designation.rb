module Relaton
  module Astm
    # An ASTM designation, as the DOI suffix of a Crossref deposit spells it.
    #
    # ASTM's DOI is the designation: `10.1520/f0136-11` is `ASTM F0136-11`,
    # `10.1520/a0213_a0213m-10a` is the dual-designation `ASTM
    # A0213/A0213M-10A` (the deposit writes the slash of a dual designation as
    # an underscore), and `10.1520/d6973-14r24` is the reaffirmed
    # `ASTM D6973-14R24`. The Crossref `title` of a standard carries no
    # designation at all, so the DOI is the only place it is stated.
    #
    # The printed designation is the record's primary docidentifier, and
    # {#pubid} is that same string parsed by `Pubid::Astm` — a parse miss is
    # data (a designation shape the grammar does not read yet: the
    # reaffirmation, letter-suffix and editorial-change forms), never a reason
    # to drop the document. The record is stored and left out of the index.
    #
    # The DOI suffix is an encoding of the designation, not always the printed
    # face itself (relaton-data-astm#1): the joint publishers are glued
    # (`isoastm51026-15` is `ASTM ISO/ASTM 51026-15`, `naceastmg0031-12` is
    # `ASTM NACE/ASTM G0031-12`), a dual unit can be glued or lose its M
    # (`a441a441m-85`, `a0199_a0199`), the reapproval year can come
    # unparenthesised or carry its own sub-year (`a0695-90b95e01`,
    # `b0567-98r09a`). {.from_doi} decodes those onto the printed designation
    # — the same folds `Pubid::Astm::Identifier.preparse` applies to the
    # legacy strings — so the record carries the printed face.
    class Designation
      DOI_PREFIX = "10.1520/".freeze

      # `D6973-14R24`: an edition year followed by a reaffirmation year.
      REAFFIRMED = /-\d{2}R\d{2}\z/i
      # The edition year of a dated designation: `F0136-11`, `A0213/A0213M-10A`.
      DATED = /-(\d{2})(?:[A-Z]|\z)/i

      # The DOI-suffix spellings decoded by {.from_doi} (relaton-data-astm#1).
      # The joint families: the publisher marks are glued after the
      # underscore-to-slash rewrite, and IEC/ASTM's part takes a dot.
      ISO_ASTM_GLUED = /\AISOASTM(\d+)/.freeze
      ANSI_ASTM_ISO_GLUED = /\AANSIASTMISO(\d+)/.freeze
      NACE_ASTM_GLUED = /\ANACEASTM([A-Z]\d+)/.freeze
      IEC_ASTM_PART = /\AIEC\/ASTM(\d+)\.(\d+)/.freeze
      # A dual unit glued on the suffix, and a slash pair whose M was dropped.
      DUAL_UNIT_GLUED = /\A([A-G])(\d{3,4})\1\2M(-\d{2}.*)\z/.freeze
      DUAL_UNIT_MISSING_M = /\A([A-G])(\d{3,4})\/\1\2(-\d{2}.*)?\z/.freeze
      # The reapproval spellings: unparenthesised two-digit year, and the
      # reapproval's own sub-year (`B0567-98R09A` is `B567-98(2009a)`).
      BARE_REAPPROVAL = /\A([A-G]\d{4}-\d{2})([A-E])(\d{2})E(\d+)\z/.freeze
      REAPPROVAL_SUB_YEAR = /\A([A-G]\d{4}-\d{2})R(\d{2})([A-Za-z])\z/.freeze

      # A ballot/editorial DOI (`E0255-07R14-E010114`): a second deposit of the
      # standard whose own DOI record already exists (`E0255-07R14`), not a
      # designation of its own.
      BALLOT_SUFFIX = /-E\d{6}\z/i.freeze
      # The ASTM e-book chapter scheme (`MNLDS67D2016FM`, the DS67D handbook's
      # front matter and chapters): internal structure of one publication, not
      # a document of the dataset.
      E_BOOK_CHAPTER = /\Amnlds\d+[a-z]\d{4}(?:fm|\d{4})\z/i.freeze

      attr_reader :printed

      # @param work [Hash] a Crossref work
      # @return [Relaton::Astm::Designation, nil] nil when the DOI is not ASTM's
      def self.from_work(work)
        from_doi work["DOI"]
      end

      # @param doi [String, nil]
      # @return [Relaton::Astm::Designation, nil] nil for a DOI of another
      #   prefix, a ballot duplicate or an e-book chapter
      def self.from_doi(doi)
        text = doi.to_s.strip
        # A DOI nested inside the suffix (`10.1520/10.1520/iec/astm62885.6-18`)
        # is the deposit's own error; the inner suffix is the designation.
        suffix = text.sub(/\A(?:#{Regexp.escape DOI_PREFIX})+/i, "")
        return if suffix.empty? || suffix == text
        return if suffix.match?(BALLOT_SUFFIX) || suffix.match?(E_BOOK_CHAPTER)

        new("ASTM #{decode_suffix(suffix.upcase.tr('_', '/'))}")
      end

      # The DOI suffix's designation, its encoding folded onto the printed face.
      # @param suffix [String] the upper-cased suffix, underscores as slashes
      # @return [String]
      def self.decode_suffix(suffix)
        decoded = suffix.dup
        decoded = decoded.sub(ISO_ASTM_GLUED, 'ISO/ASTM \1')
        decoded = decoded.sub(ANSI_ASTM_ISO_GLUED, 'ANSI/ASTM/ISO \1')
        decoded = decoded.sub(NACE_ASTM_GLUED, 'NACE/ASTM \1')
        decoded = decoded.sub(IEC_ASTM_PART, 'IEC/ASTM \1-\2')
        decoded = decoded.sub(DUAL_UNIT_GLUED, '\1\2/\1\2M\3')
        decoded = decoded.sub(DUAL_UNIT_MISSING_M, '\1\2/\1\2M\3')
        if (m = BARE_REAPPROVAL.match(decoded))
          decoded = "#{m[1]}#{m[2]}(#{expand_year(m[3])})E#{m[4]}"
        end
        if (m = REAPPROVAL_SUB_YEAR.match(decoded))
          decoded = "#{m[1]}(#{expand_year(m[2])}#{m[3]})"
        end
        decoded
      end

      # @param two [String] a two-digit year
      # @return [String] the four-digit year it stands for
      def self.expand_year(two)
        number = two.to_i
        # ASTM designations are two-digit years since 1951 and the deposit
        # holds nothing older, so a year above the current one is the 1900s.
        ((number > Date.today.year % 100 ? 1900 : 2000) + number).to_s
      end

      # @param printed [String] the printed designation, `ASTM F0136-11`
      def initialize(printed)
        @printed = printed
      end

      def to_s
        printed
      end
      alias native printed

      # @return [String] the docidentifier type this designation prints as
      def docid_type
        "ASTM"
      end

      # @return [Boolean] the designation carries a reaffirmation year
      def reaffirmed?
        printed.match?(REAFFIRMED)
      end

      # The publication stage. A designation that carries a reaffirmation year
      # is the affirmed edition of an older standard; the deposit holds no
      # withdrawn or superseded marker, so everything else is published.
      #
      # @return [String] the stage content
      def stage
        reaffirmed? ? "reaffirmed" : "published"
      end

      # @return [Pubid::Astm::Identifier, nil] nil when the grammar cannot read it
      def pubid
        @pubid ||= begin
          ::Pubid::Astm::Identifier.parse printed
        rescue ::Pubid::Errors::Error, ArgumentError
          nil
        end
      end

      # The designation's edition year: the grammar's where it reads one, and
      # the printed form's where it does not (`ASTM D6973-14R24` is the 2014
      # edition reaffirmed in 2024, and the grammar does not read it yet).
      #
      # @return [String, nil] the four-digit year
      def year
        parsed = pubid&.year
        return parsed.to_s if parsed

        two = printed[DATED, 1]
        expand_year(two) if two
      end

      private

      # @param two [String] a two-digit year
      # @return [String] the four-digit year it stands for
      def expand_year(two)
        self.class.expand_year(two)
      end
    end
  end
end
