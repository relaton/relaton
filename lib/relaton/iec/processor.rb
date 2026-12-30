require_relative "../core/processor"

module Relaton
  module Iec
    class Processor < Core::Processor
      def initialize
        @short = :relaton_iec
        @prefix = "IEC"
        @pubid_flavor = :Iec # global prefixes sourced from Pubid::Iec.prefixes
        @defaultprefix = %r{^(IEC\s|CISPR\s|IEV($|\s)|CEI\s)} # CEI: IEC's French spelling (relaton#243)
        @idtype = "IEC"
        @datasets = %w[iec-harmonized-all iec-harmonized-latest]
      end

      # @param code [String]
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Iec::ItemData, nil]
      def get(code, date, opts)
        require_relative "../iec"
        Bibliography.get(code, date, opts)
      end

      # `Bibliography.get` selects among editions and filters the item's
      # relations, dates and status by the publication date range.
      def filters_date_range?
        true
      end

      #
      # Fetch all the documents from a source
      #
      # @param [String] source source name (iec-harmonized-all, iec-harmonized-latest)
      # @param [Hash] opts
      # @option opts [String] :output directory to output documents
      # @option opts [String] :format output format (xml, yaml, bibxml)
      #
      def fetch_data(source, opts)
        require_relative "data_fetcher"
        DataFetcher.fetch(source, **opts)
      end

      # `IEV` is not a document identifier (`get` answers it with the IEV
      # vocabulary), so it gets no key: it is not cached.
      def cache_pubid(ref)
        ref.strip.casecmp?("IEV") ? nil : super
      end

      # @param xml [String]
      # @return [Relaton::Iec::ItemData]
      def from_xml(xml)
        require_relative "../iec"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Iec::ItemData]
      def from_yaml(yaml)
        require_relative "../iec"
        Item.from_yaml yaml
      end

      # Returns hash of XML grammar
      # @return [String]
      def grammar_hash
        require_relative "../iec"
        @grammar_hash ||= ::Relaton::Iec.grammar_hash
      end

      # @param code [String]
      # @return [String, nil]
      # Only a URN: `Relaton::Iec.urn_to_code` splits on `:`, so it would
      # rewrite any reference with enough colons
      # (`IEC 60034-1:1969+AMD1:1977+AMD2:1979+AMD3:1980 CSV`).
      def urn_to_code(code)
        return unless code.match?(/\Aurn:/i)

        require_relative "../iec"
        Relaton::Iec.urn_to_code code
      end

      #
      # Remove index file
      #
      def remove_index_file
        require_relative "../iec"
        Relaton::Index.find_or_create(:iec, url: true, file: "#{INDEXFILE}.yaml").remove_file
      end
    end
  end
end
