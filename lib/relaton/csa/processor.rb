require_relative "../core/processor"

module Relaton
  module Csa
    # The CSA Group flavor's processor. CSA owns the `CSA` prefix and, as
    # `Pubid::Csa.prefixes` states, the `CAN/CSA` form its Canadian-adopted
    # standards print with. A joint `ASME …/CSA B45.2` designation keeps its
    # own parse (`Pubid::Asme`) and routes to the flavor its printed lead
    # names.
    class Processor < Relaton::Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_csa
        @prefix = "CSA"
        @defaultprefix = /\A(?:CAN\/)?CSA[-\s]/i
        @idtype = "CSA"
        @datasets = %w[csa-catalogue]
        @pubid_flavor = :Csa
      end

      # @param code [String, Pubid::Csa::Identifier] `CSA A123.1:19`
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Csa::ItemData, nil]
      def get(code, date, opts)
        require_relative "../csa"
        Bibliography.get code, date, opts
      end

      # @param xml [String]
      # @return [Relaton::Csa::ItemData]
      def from_xml(xml)
        require_relative "../csa"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Csa::ItemData]
      def from_yaml(yaml)
        require_relative "../csa"
        Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../csa"
        @grammar_hash ||= Csa.grammar_hash
      end

      def remove_index_file
        require_relative "../csa"
        Relaton::Index.find_or_create(:csa, url: true,
                                            file: "#{INDEXFILE}.yaml").remove_file
      end
    end
  end
end
