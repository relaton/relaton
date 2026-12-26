require_relative "../core/processor"

module Relaton
  module Asme
    # The ASME International flavor's processor. ASME owns the `ASME` prefix and
    # the Crossref prefix `10.1520` dataset; a joint `ANSI/ASME …` designation
    # still parses as `Pubid::Ansi` and routes to ANSI, whose co-publisher
    # fall-through asks this flavor.
    class Processor < Relaton::Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_asme
        @prefix = "ASME"
        @defaultprefix = /^ASME\s/
        @idtype = "ASME"
        @datasets = %w[asme-catalogue]
        @pubid_flavor = :Asme
      end

      # @param code [String, Pubid::Asme::Identifier] `ASME F0136-11`
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Asme::ItemData, nil]
      def get(code, date, opts)
        require_relative "../asme"
        Bibliography.get code, date, opts
      end

      # @param xml [String]
      # @return [Relaton::Asme::ItemData]
      def from_xml(xml)
        require_relative "../asme"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Asme::ItemData]
      def from_yaml(yaml)
        require_relative "../asme"
        Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../asme"
        @grammar_hash ||= Asme.grammar_hash
      end

      def remove_index_file
        require_relative "../asme"
        Relaton::Index.find_or_create(:asme, url: true,
                                            file: "#{INDEXFILE}.yaml").remove_file
      end
    end
  end
end
