require_relative "../shareable"

module Relaton
  module Ashrae
    # An ASHRAE designation, and the document series `Pubid::Ashrae` reads out
    # of it.
    #
    # ASHRAE prints its document series in the designation: `ASHRAE Standard
    # 62.1-2022` is a standard, `ASHRAE Guideline 36-2018` a guideline, and a
    # designation carrying `RA2024` the reaffirmed edition of the standard it
    # names. `Pubid::Ashrae` parses all of them to a class whose serialized
    # `_type` names the series, so the doctype is a table over that key rather
    # than a re-parse of the printed text.
    class Designation
      # The publisher token every ASHRAE designation's docidentifier carries.
      PUBLISHER = "ASHRAE".freeze

      # The document series a `Pubid::Ashrae` type key maps onto. Everything
      # not listed — a standard, a combined addenda package — is a standard.
      DOCTYPES = Relaton::Shareable.deep_freeze({
        "guideline" => "guideline",
        "addendum" => "addendum",
        "errata" => "errata",
        "interpretation" => "interpretation",
      }).freeze

      attr_reader :printed

      # @param text [String] a printed designation, `ASHRAE Standard 62.1-2022`
      # @return [Relaton::Ashrae::Designation]
      def self.parse(text)
        new(text.to_s.strip)
      end

      # @param printed [String]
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

      # @return [Pubid::Ashrae::Identifier, nil] nil when the grammar cannot
      #   read the designation
      def pubid
        @pubid ||= begin
          ::Pubid::Ashrae::Identifier.parse printed
        rescue ::Pubid::Errors::Error, ArgumentError
          nil
        end
      end

      # The designation as the identifier renders it where the grammar reads
      # one — the form a `Db` cache key parses back to, and what the index row
      # keys on — and the printed form where it does not.
      #
      # @return [String]
      def canonical
        pubid&.to_s || printed
      end

      # The document series, read off the parsed identifier's own type key.
      #
      # @return [String] the doctype content
      def doctype
        DOCTYPES.fetch(type_key, "standard")
      end

      # The publication stage. A designation carrying an `RA<year>`
      # reaffirmation is the affirmed edition of an older standard; ASHRAE
      # prints no withdrawn marker in a designation, so everything else is
      # published.
      #
      # @return [String] the stage content
      def stage
        pubid&.to_hash&.key?("reaffirmed") ? "reaffirmed" : "published"
      end

      private

      # The serialized hash is string-keyed, and `_type` is the key the
      # published index row carries.
      #
      # @return [String, nil]
      def type_key
        pubid&.to_hash&.fetch("_type", nil).to_s.delete_prefix("pubid:ashrae:")
      end
    end
  end
end
