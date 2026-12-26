require_relative "../core/processor"

module Relaton
  module Astm
    # The ASTM International flavor's processor. ASTM owns the `ASTM` prefix and
    # the Crossref prefix `10.1520` dataset; a joint `ANSI/ASTM …` designation
    # still parses as `Pubid::Ansi` and routes to ANSI, whose co-publisher
    # fall-through asks this flavor.
    class Processor < Relaton::Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_astm
        @prefix = "ASTM"
        @defaultprefix = /^ASTM\s/
        @idtype = "ASTM"
        @datasets = %w[astm-crossref]
        @pubid_flavor = :Astm
      end

      # @param code [String, Pubid::Astm::Identifier] `ASTM F0136-11`
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Astm::ItemData, nil]
      def get(code, date, opts)
        require_relative "../astm"
        Bibliography.get code, date, opts
      end

      # @param xml [String]
      # @return [Relaton::Astm::ItemData]
      def from_xml(xml)
        require_relative "../astm"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Astm::ItemData]
      def from_yaml(yaml)
        require_relative "../astm"
        Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../astm"
        @grammar_hash ||= Astm.grammar_hash
      end

      def remove_index_file
        require_relative "../astm"
        Relaton::Index.find_or_create(:astm, url: true,
                                            file: "#{INDEXFILE}.yaml").remove_file
      end
    end
  end
end
