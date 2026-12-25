# frozen_string_literal: true

require_relative "../core/processor"

module Relaton
  module Gb
    class Processor < Relaton::Core::Processor
      def initialize
        @short = :relaton_gb
        @prefix = "CN"
        # Global prefixes come from Pubid::Gb.prefixes. "CN" is not one of
        # them, so it leaves the register; routing still reads @prefix.
        @pubid_flavor = :Gb
        @defaultprefix = %r{^(GB|GB/T|GB/Z) }
        @idtype = "Chinese Standard"
      end

      # @param code [String]
      # @param date [String, NilClass] year
      # @param opts [Hash]
      # @return [Relaton::Gb::ItemData, nil]
      def get(code, date, opts)
        require_relative "../gb"
        Bibliography.get(code, date, opts)
      end

      # @param xml [String]
      # @return [Relaton::Gb::ItemData]
      def from_xml(xml)
        require_relative "../gb"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Gb::ItemData]
      def from_yaml(yaml)
        require_relative "../gb" # defines Item — cache reads hit this cold
        Item.from_yaml yaml
      end

      # Returns hash of XML grammar
      # @return [String]
      def grammar_hash
        require_relative "../gb"
        @grammar_hash ||= ::Relaton::Gb.grammar_hash
      end

      # `Bibliography.search` requires the scraper the reference selects inside
      # the method (`gb_scraper`, `t_scraper`, `sec_scraper`), so all three are
      # on the fetch path `Relaton.prepare!` loads in the main Ractor
      # (docs/ractor.md).
      #
      # @return [Array<String>]
      def runtime_requires
        super + %w[
          relaton/gb/gb_scraper relaton/gb/t_scraper relaton/gb/sec_scraper
        ]
      end
    end
  end
end
