require_relative "../core/processor"

module Relaton
  module Niso
    # The NISO flavor's processor. NISO owns the `NISO` prefix and its own
    # Crossref dataset; joint `ANSI/NISO …` designations route to ANSI by
    # their `Pubid::Ansi` parse and reach this flavor through ANSI's
    # co-publisher fall-through, where `query_pubid` also reads them.
    class Processor < Relaton::Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_niso
        @prefix = "NISO"
        @defaultprefix = /^NISO\s/
        @idtype = "NISO"
        @datasets = %w[niso-crossref]
        @pubid_flavor = :Niso
      end

      # @param code [String, Pubid::Niso::Identifier, Pubid::Ansi::Identifier]
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Niso::ItemData, nil]
      def get(code, date, opts)
        require_relative "../niso"
        Bibliography.get code, date, opts
      end

      # @param source [String] `niso-crossref`
      # @param opts [Hash] `output:`, `format:`
      def fetch_data(source, opts)
        require_relative "data_fetcher"
        DataFetcher.fetch(source, **opts)
      end

      # @param xml [String]
      # @return [Relaton::Niso::ItemData]
      def from_xml(xml)
        require_relative "../niso"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Niso::ItemData]
      def from_yaml(yaml)
        require_relative "../niso"
        Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../niso"
        @grammar_hash ||= Niso.grammar_hash
      end

      # The Db cache key: NISO's pubid, or the `Pubid::Ansi` identifier for a
      # joint ANSI/NISO designation reached as ANSI's co-publisher.
      #
      # @param ref [String]
      # @return [Pubid::Identifier, nil]
      def cache_pubid(ref)
        return joint_pubid(ref) if joint_reference?(ref)

        super
      end

      def remove_index_file
        require_relative "../niso"
        Relaton::Index.find_or_create(:niso, url: true,
                                            file: "#{INDEXFILE}.yaml").remove_file
      end

      private

      def joint_reference?(ref)
        ref.to_s.strip.start_with? "ANSI/NISO"
      end

      def joint_pubid(ref)
        require "pubid"
        text = ref.to_s.strip
        id = ::Pubid::Ansi::Identifier.parse text
        id if id.copublishers.map(&:to_s).include?("NISO")
      rescue ::Pubid::Errors::Error, ArgumentError
        nil
      end
    end
  end
end
