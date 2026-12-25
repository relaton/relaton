require_relative "../core/processor"

module Relaton
  module Itu
    class Processor < Relaton::Core::Processor
      def initialize
        @short = :relaton_itu
        @prefix = "ITU"
        @pubid_identifier = :Itu # Db cache key
        @defaultprefix = %r{^ITU\s}
        @idtype = "ITU"
        @datasets = %w[itu-r itu-t]
      end

      # @param code [String]
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Itu::ItemData, nil]
      def get(code, date, opts)
        require_relative "../itu"
        Bibliography.get(code, date, opts)
      end

      #
      # Harvest a dataset. Only "itu-t" harvests (the searchRecs corpus); "itu-r"
      # raises — its bulk-enumeration endpoint is gone (issue #75) — and it stays
      # in @datasets on purpose, so a stray `relaton fetch-data itu-r` surfaces
      # that error instead of the registry's warn-and-exit-0 for an unknown
      # dataset.
      #
      # @param [String] source source name (itu-t; itu-r raises)
      # @param [Hash] opts
      # @option opts [String] :output directory to output documents, default is data
      # @option opts [String] :format output format, default is yaml
      #
      def fetch_data(source, opts)
        require_relative "data_fetcher"
        DataFetcher.fetch(source, **opts)
      end

      # @param xml [String]
      # @return [Relaton::Itu::ItemData]
      def from_xml(xml)
        require_relative "../itu"
        Item.from_xml xml
      end

      # @param yaml [Hash]
      # @return [Relaton::Itu::ItemData]
      def from_yaml(yaml)
        require_relative "../itu"
        Item.from_yaml yaml
      end

      # Returns hash of XML grammar
      # @return [String]
      def grammar_hash
        require_relative "../itu"
        @grammar_hash ||= Itu.grammar_hash
      end

      #
      # Remove index file
      #
      def remove_index_file
        require_relative "../itu"
        Relaton::Index.find_or_create(
          :itu, url: true, file: "#{INDEXFILE}.yaml"
        ).remove_file
      end

      # `Itu::HitCollection#recommendation_hit` requires `data_parser_t` inside
      # the method to canonicalise a rec name, so it is on the fetch path
      # `Relaton.prepare!` loads in the main Ractor (docs/ractor.md).
      #
      # @return [Array<String>]
      def runtime_requires
        super + %w[relaton/itu/data_parser_t]
      end
    end
  end
end
