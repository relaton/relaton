require_relative "../shareable"

module Relaton
  module Csa
    # A CSA designation, and the document class `Pubid::Csa` reads out of it.
    #
    # CSA prints its standard numbers with a letter prefix and a two- or
    # four-digit year, with either separator — `CSA A123.1:19`, `CSA Z662-23`,
    # `CSA C22.1-21` — and marks an adopted or amended document in the
    # designation itself (`CAN/CSA-Z662`, `CSA Z243.1-09 (R2019)`). A
    # `Pubid::Csa` identifier serializes a `_type` that names the class, so the
    # doctype is a table over that key rather than a re-parse of the printed
    # text.
    class Designation
      # The publisher token every CSA designation's docidentifier carries.
      PUBLISHER = "CSA".freeze

      # The document class a `Pubid::Csa` type key maps onto. Everything not
      # listed — the electrical code and anything else — is a standard.
      DOCTYPES = Relaton::Shareable.deep_freeze({
        "amendment" => "amendment",
        "package" => "package",
        "series" => "series",
        "bundled" => "bundle",
        "canadian-adopted" => "canadian-adopted",
        "csa-adopted" => "csa-adopted",
        "combined" => "combined",
      }).freeze

      attr_reader :printed

      # @param text [String] a printed designation, `CSA A123.1:19`
      # @return [Relaton::Csa::Designation]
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

      # @return [Pubid::Csa::Identifier, nil] nil when the grammar cannot read
      #   the designation
      def pubid
        @pubid ||= begin
          ::Pubid::Csa::Identifier.parse printed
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

      # The document class, read off the parsed identifier's own type key.
      #
      # @return [String] the doctype content
      def doctype
        DOCTYPES.fetch(type_key, "standard")
      end

      # The publication stage. A designation carrying a `(R<year>)`
      # reaffirmation is the affirmed edition of an older standard; the store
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
        pubid&.to_hash&.fetch("_type", nil).to_s.delete_prefix("pubid:csa:")
      end
    end
  end
end
