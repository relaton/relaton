# frozen_string_literal: true

require_relative "../core/processor"

module Relaton
  module Nema
    # The NEMA flavor's processor. NEMA owns the `NEMA` prefix and the
    # `ANSI NEMA` / `ANSI/NEMA` forms the NEMA Standards Store prints; its
    # dataset is the store's commerce API (`nema-store`).
    class Processor < Relaton::Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_nema
        @prefix = "NEMA"
        @defaultprefix = %r{^(?:ANSI\s+)?NEMA\s|^ANSI/(?:\w+/)*NEMA\s}i
        @idtype = "NEMA"
        @datasets = %w[nema-store]
        @pubid_flavor = :Nema
      end

      # @param code [String, Pubid::Nema::Identifier]
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Nema::ItemData, nil]
      def get(code, date, opts)
        require_relative "../nema"
        Bibliography.get code, date, opts
      end

      # @param source [String] `nema-store`
      # @param opts [Hash] `output:`, `format:`
      def fetch_data(source, opts)
        require_relative "data_fetcher"
        DataFetcher.fetch(source, **opts)
      end

      # @param xml [String]
      # @return [Relaton::Nema::ItemData]
      def from_xml(xml)
        require_relative "../nema"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Nema::ItemData]
      def from_yaml(yaml)
        require_relative "../nema"
        Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../nema"
        @grammar_hash ||= Nema.grammar_hash
      end

      def remove_index_file
        require_relative "../nema"
        Relaton::Index.find_or_create(:nema, url: true,
                                              file: "#{INDEXFILE}.yaml").remove_file
      end
    end
  end
end
