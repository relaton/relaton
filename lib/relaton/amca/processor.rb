require_relative "../core/processor"

module Relaton
  module Amca
    # The AMCA flavor's processor. AMCA owns the `AMCA` prefix and, as
    # `Pubid::Amca.prefixes` states, the joint `ANSI/AMCA` form its
    # ANSI-approved standards print with.
    class Processor < Relaton::Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_amca
        @prefix = "AMCA"
        @defaultprefix = /\A(?:ANSI\/)?AMCA\s/i
        @idtype = "AMCA"
        @datasets = %w[amca-catalogue]
        @pubid_flavor = :Amca
      end

      # @param code [String, Pubid::Amca::Identifier] `AMCA Standard 803-26`
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Amca::ItemData, nil]
      def get(code, date, opts)
        require_relative "../amca"
        Bibliography.get code, date, opts
      end

      # @param xml [String]
      # @return [Relaton::Amca::ItemData]
      def from_xml(xml)
        require_relative "../amca"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Amca::ItemData]
      def from_yaml(yaml)
        require_relative "../amca"
        Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../amca"
        @grammar_hash ||= Amca.grammar_hash
      end

      def remove_index_file
        require_relative "../amca"
        Relaton::Index.find_or_create(:amca, url: true,
                                             file: "#{INDEXFILE}.yaml").remove_file
      end
    end
  end
end
