require_relative "../core/processor"

module Relaton
  module Ansi
    # ANSI designations (relaton#45). The flavor owns the `ANSI` prefix, so
    # an ANSI-led reference routes here by its parse instead of to IEEE by
    # a prefix regex. A curated record answers when one exists; otherwise a
    # fetch falls through to the co-publishers' flavors, each with its own
    # parse, key and cache.
    class Processor < Relaton::Core::Processor
      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_ansi
        @prefix = "ANSI"
        @pubid_flavor = :Ansi # prefixes and the Db cache key
        @defaultprefix = %r{^ANSI[\s/]}
        @idtype = "ANSI"
        @datasets = %w[]
      end

      # @param code [String, Pubid::Ansi::Identifier]
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Bib::ItemData, nil]
      def get(code, date, opts)
        require_relative "../ansi"
        ::Relaton::Ansi::Bibliography.get code, date, opts
      end

      # The co-publishers the parse names (`ANSI/IEEE 528` → IEEE). A bare
      # designation names none, and the series IEEE administers for ANSI
      # (C37, C63, N…) are in IEEE's catalogue: IEEE is their co-publisher
      # until ANSI's own data lands.
      #
      # @param pubid [Pubid::Ansi::Identifier]
      # @return [Array<String>]
      def copublishers(pubid)
        list = super
        list.empty? ? ["IEEE"] : list
      end

      # An ANSI record is a plain bibliographic item.
      #
      # @param xml [String]
      # @return [Relaton::Bib::ItemData]
      def from_xml(xml)
        require_relative "../bib"
        ::Relaton::Bib::Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Bib::ItemData]
      def from_yaml(yaml)
        require_relative "../bib"
        ::Relaton::Bib::Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../ansi"
        @grammar_hash ||= ::Relaton::Ansi.grammar_hash
      end
    end
  end
end
