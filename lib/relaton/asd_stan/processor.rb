require_relative "../core/processor"

module Relaton
  module AsdStan
    # The ASD-STAN flavor's processor. ASD-STAN owns the `ASD-STAN` prefix and
    # the tokens its programmes print without it — the S-Series `S1000D` …
    # `SX000i`, `ASD-STE100`, `SM-0001` — which `Pubid::AsdStan.prefixes`
    # states, so the global prefix register reads them from pubid.
    class Processor < Relaton::Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_asd_stan
        @prefix = "ASD-STAN"
        @defaultprefix = /^ASD-(?:STAN\s|STE100\b)/i
        @idtype = "ASD-STAN"
        @datasets = %w[asd-stan-catalogue]
        @pubid_flavor = :AsdStan
      end

      # @param code [String, Pubid::AsdStan::Identifier] `S1000D`
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::AsdStan::ItemData, nil]
      def get(code, date, opts)
        require_relative "../asd_stan"
        Bibliography.get code, date, opts
      end

      # @param xml [String]
      # @return [Relaton::AsdStan::ItemData]
      def from_xml(xml)
        require_relative "../asd_stan"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::AsdStan::ItemData]
      def from_yaml(yaml)
        require_relative "../asd_stan"
        Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../asd_stan"
        @grammar_hash ||= AsdStan.grammar_hash
      end

      def remove_index_file
        require_relative "../asd_stan"
        Relaton::Index.find_or_create("asd-stan", url: true,
                                                  file: "#{INDEXFILE}.yaml").remove_file
      end
    end
  end
end
