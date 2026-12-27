require_relative "../core/processor"

module Relaton
  module Ashrae
    # The ASHRAE flavor's processor. ASHRAE owns the `ASHRAE` prefix and, as
    # `Pubid::Ashrae.prefixes` states, the joint `ANSI/ASHRAE` form its
    # ANSI-approved standards print with. A joint `ANSI/ASHRAE/NEMA …`
    # designation keeps its own parse and routes to the flavor its printed lead
    # names.
    class Processor < Relaton::Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_ashrae
        @prefix = "ASHRAE"
        @defaultprefix = /\A(?:ANSI\/)?ASHRAE\s/i
        @idtype = "ASHRAE"
        @datasets = %w[ashrae-catalogue]
        @pubid_flavor = :Ashrae
      end

      # @param code [String, Pubid::Ashrae::Identifier] `ASHRAE 62.1-2022`
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Ashrae::ItemData, nil]
      def get(code, date, opts)
        require_relative "../ashrae"
        Bibliography.get code, date, opts
      end

      # @param xml [String]
      # @return [Relaton::Ashrae::ItemData]
      def from_xml(xml)
        require_relative "../ashrae"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Ashrae::ItemData]
      def from_yaml(yaml)
        require_relative "../ashrae"
        Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../ashrae"
        @grammar_hash ||= Ashrae.grammar_hash
      end

      def remove_index_file
        require_relative "../ashrae"
        Relaton::Index.find_or_create(:ashrae, url: true,
                                                file: "#{INDEXFILE}.yaml").remove_file
      end
    end
  end
end
