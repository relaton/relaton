require_relative "../shareable"

module Relaton
  module Amca
    # An AMCA designation, as a document page states it in its heading.
    #
    # AMCA prints a document's designation and title as one heading, the two
    # separated by a bar: `ANSI/AMCA Standard 208-18  | Calculation of the Fan
    # Energy Index`. {Designation.heading} splits it, and `Pubid::Amca` reads
    # the designation whole — the ANSI co-publisher's token, the series and the
    # two-digit year (`208-18`), and the reaffirmation a publication carries
    # (`AMCA Publication 200-95 (R2011)`).
    class Designation
      # The publisher token every AMCA designation prints with, and the
      # co-publisher an ANSI-approved standard carries.
      PUBLISHER = "AMCA".freeze

      # The separator between a page heading's designation and its title.
      SEPARATOR = "|".freeze

      # The document class a `Pubid::Amca` type key maps onto. Everything
      # else — the 99-series standards handbook, an ANSI-approved standard — is
      # a standard.
      DOCTYPES = Relaton::Shareable.deep_freeze({
        "publication" => "publication",
        "interpretation" => "interpretation",
      }).freeze

      # The edition year of a designation, as two digits: `208-18`, `200-95`.
      DATED = /-(\d{2})(?:\b|\s|\()/i

      attr_reader :printed

      # One designation, from a page heading's designation half.
      #
      # @param text [String] `ANSI/AMCA Standard 208-18`
      # @return [Relaton::Amca::Designation]
      def self.for(text)
        new(text.to_s.strip)
      end

      # A page heading split into its designation and its title.
      #
      # @param heading [String] `ANSI/AMCA Standard 208-18  | Calculation of …`
      # @return [Array(String, String)] the designation, and the title (empty
      #   for a heading that states none)
      def self.heading(heading)
        designation, _, title = heading.to_s.partition(SEPARATOR)
        [self.for(designation).printed, title.strip.gsub(/\s+/, " ")]
      end

      # @param printed [String] `AMCA Publication 200-95 (R2011)`
      def initialize(printed)
        @printed = printed
      end

      def to_s
        printed
      end
      alias native printed

      # @return [String] the docidentifier type this designation prints as
      def docid_type
        PUBLISHER
      end

      # @return [Pubid::Amca::Identifier, nil] nil when the grammar cannot
      #   read the designation
      def pubid
        @pubid ||= begin
          ::Pubid::Amca::Identifier.parse printed
        rescue ::Pubid::Errors::Error, ArgumentError
          nil
        end
      end

      # The designation as the identifier renders it where the grammar reads
      # one — the form a `Db` cache key parses back to, and what the index row
      # keys on — and the page's own printed form where it does not.
      #
      # @return [String]
      def canonical
        pubid&.to_s || printed
      end

      # The designation's edition year as four digits: AMCA states a year as
      # its last two (`208-18` is the 2018 edition, `303-79` the 1979 one), so
      # a year above the current one is the 1900s.
      #
      # @return [String, nil]
      def year
        two = printed[DATED, 1]
        expand_year(two) if two
      end

      # @return [String, nil] the reaffirmation year, when the designation
      #   carries one
      def reaffirmation_year
        parsed = pubid&.to_hash&.fetch("reaffirmed", nil)
        parsed.to_s if parsed
      end

      # @return [String] the doctype content
      def doctype
        DOCTYPES.fetch(type_key, "standard")
      end

      # The publication stage. A designation carrying a `(R<year>)`
      # reaffirmation is the affirmed edition of an older document; AMCA's
      # pages carry no withdrawn marker, so everything else is published.
      #
      # @return [String] the stage content
      def stage
        reaffirmation_year ? "reaffirmed" : "published"
      end

      private

      # @param two [String] a two-digit year
      # @return [String] the four-digit year it stands for
      def expand_year(two)
        number = two.to_i
        ((number > Date.today.year % 100 ? 1900 : 2000) + number).to_s
      end

      # The serialized hash is string-keyed, and `_type` is the key the
      # published index row carries.
      #
      # @return [String, nil]
      def type_key
        pubid&.to_hash&.fetch("_type", nil).to_s.delete_prefix("pubid:amca:")
      end
    end
  end
end
