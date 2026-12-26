require_relative "../shareable"

module Relaton
  module Asme
    # An ASME designation for one edition of one catalogue product.
    #
    # The catalogue states a product's printed designators in
    # `WebsiteProductGrouping.FullDesignator` — a list, because one product may
    # sell under two faces (`A17.1` and the joint `A17.1/CSA B44`), and because
    # a bilingual pair is not two documents. The entry that carries the most of
    # the identity — a co-publisher's token, the `ASME` prefix — is the primary
    # one: the longest entry wins, deterministically.
    #
    # The edition is the year the product's `Editions` list names, and every
    # edition is its own document: `ASME B73.1-2026` and `ASME B73.1-2020` are
    # two records that share one product page. A product the catalogue publishes
    # in Spanish carries the language in the designator
    # (`ASME Y14.5 (SPANISH)-2009`), which `Pubid::Asme` reads as the `language`
    # of the identifier and renders after the year.
    class Designation
      # The publisher token every ASME designation prints with.
      PUBLISHER = "ASME".freeze

      # The tokens a printed designator may already start with — ASME's own and
      # the co-publishers of a joint code.
      LEADING = /\A(?:ASME|ASSE|ISO|ANS|ANSI)\b/i

      # The document classes ASME's catalogue holds, by designator family.
      # Everything else is a standard.
      DOCTYPES = Relaton::Shareable.deep_freeze([
        [/\ABPVC\.CC\.|\ABPVC-CC-/i, "code-case"],
        [/\ABPVC\b/i, "boiler-and-pressure-vessel-code"],
        [/\AY14\.5(?:[.\-]|\z)/i, "y14.5-series"],
      ]).freeze

      attr_reader :printed, :year

      # One designation, from the catalogue's printed form and the edition year.
      #
      # @param designator [String] `FullDesignator` entry, `B73.1`
      # @param year [String, nil] the edition year, `2026`
      # @return [Relaton::Asme::Designation]
      def self.for(designator, year)
        printed = designator.to_s.strip
        printed = "#{PUBLISHER} #{printed}" unless printed.match?(LEADING)
        printed = "#{printed}-#{year}" if year && !printed.end_with?("-#{year}")
        new(printed, year.to_s)
      end

      # The primary printed designator of a catalogue product.
      #
      # @param product [Hash] `WebsiteProductGrouping`
      # @return [String, nil] nil for a product with no designator
      def self.primary_of(product)
        Array(product["FullDesignator"]).map(&:to_s).reject(&:empty?)
          .max_by { |designator| [designator.length, designator] }
      end

      # @param printed [String] `ASME B73.1-2026`
      # @param year [String, nil] the edition year
      def initialize(printed, year = nil)
        @printed = printed
        @year = year
      end

      def to_s
        printed
      end
      alias native printed

      # @return [String] the docidentifier type this designation prints as
      def docid_type
        PUBLISHER
      end

      # @return [Pubid::Asme::Identifier, nil] nil when the grammar cannot read it
      def pubid
        @pubid ||= begin
          ::Pubid::Asme::Identifier.parse printed
        rescue ::Pubid::Errors::Error, ArgumentError
          nil
        end
      end

      # The designation as the identifier renders it where the grammar reads
      # one — the form a `Db` cache key parses back to, and what the index row
      # keys on — and the catalogue's own printed form where it does not.
      #
      # @return [String]
      def canonical
        pubid&.to_s || printed
      end

      # @return [String] the doctype content
      def doctype
        bare = printed.sub(/\A#{PUBLISHER}\s+/i, "")
        DOCTYPES.each { |pattern, doctype| return doctype if bare.match?(pattern) }
        "standard"
      end
    end
  end
end
