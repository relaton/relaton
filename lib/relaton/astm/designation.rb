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
    class Designation
      DOI_PREFIX = "10.1520/".freeze

      # `D6973-14R24`: an edition year followed by a reaffirmation year.
      REAFFIRMED = /-\d{2}R\d{2}\z/i
      # The edition year of a dated designation: `F0136-11`, `A0213/A0213M-10A`.
      DATED = /-(\d{2})(?:[A-Z]|\z)/i

      attr_reader :printed

      # @param work [Hash] a Crossref work
      # @return [Relaton::Astm::Designation, nil] nil when the DOI is not ASTM's
      def self.from_work(work)
        from_doi work["DOI"]
      end

      # @param doi [String, nil]
      # @return [Relaton::Astm::Designation, nil] nil for a DOI of another prefix
      def self.from_doi(doi)
        text = doi.to_s.strip
        suffix = text.sub(/\A#{Regexp.escape DOI_PREFIX}/i, "")
        return if suffix.empty? || suffix == text

        new("ASTM #{suffix.upcase.tr('_', '/')}")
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
        number = two.to_i
        # ASTM designations are two-digit years since 1951 and the deposit
        # holds nothing older, so a year above the current one is the 1900s.
        ((number > Date.today.year % 100 ? 1900 : 2000) + number).to_s
      end
    end
  end
end
