require_relative "../shareable"

module Relaton
  module Api
    # An API designation, and the document series `Pubid::Api` reads out of it.
    #
    # API prints its document type in the designation: `API SPEC 5L` is a
    # specification, `API RP 14C` a recommended practice, `API TR 1142` a
    # technical report, `API STD 650` a standard, and a bare `API 5L` a typeless
    # standard. `Pubid::Api` parses all of them to a class whose serialized
    # `_type` names the series, so the doctype is a table over that key rather
    # than a re-parse of the printed text.
    class Designation
      # The document series a `Pubid::Api` type key maps onto. Everything not
      # listed — a specification, a standard, a typeless standard, a
      # continuous-operations standard, an MPMS chapter — is a standard.
      DOCTYPES = Relaton::Shareable.deep_freeze({
        "recommended-practice" => "recommended-practice",
        "technical-report" => "technical-report",
        "publication" => "report",
        "bulletin" => "bulletin",
      }).freeze

      attr_reader :printed

      # @param text [String] a printed designation, `API RP 14C`
      # @return [Relaton::Api::Designation]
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
        "API"
      end

      # @return [Pubid::Api::Identifier, nil] nil when the grammar cannot read it
      def pubid
        @pubid ||= begin
          ::Pubid::Api::Identifier.parse printed
        rescue ::Pubid::Errors::Error, ArgumentError
          nil
        end
      end

      # The document series, read off the parsed identifier's own type key.
      #
      # @return [String] the doctype content
      def doctype
        # The serialized hash is string-keyed, and `_type` is the key the
        # published index row carries.
        key = pubid&.to_hash&.fetch("_type", nil).to_s.delete_prefix("pubid:api:")
        DOCTYPES.fetch(key, "standard")
      end
    end
  end
end
