require_relative "../core/processor"

module Relaton
  module Aia
    # The AIA flavor's processor. AIA owns the `AIA` prefix and the tokens its
    # standards print without it — `NAS`, `NASM`, `NAM`, `NA`, `MS`, `SGC` —
    # which `Pubid::Aia.prefixes` states, so the global prefix register reads
    # them from pubid.
    class Processor < Relaton::Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_aia
        @prefix = "AIA"
        @defaultprefix = /\AAIA(?:\/|\s)/i
        @idtype = "AIA"
        @datasets = %w[aia-nas-mailing]
        @pubid_flavor = :Aia
      end

      # @param code [String, Pubid::Aia::Identifier] `NAS 1149 Rev 3`
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Aia::ItemData, nil]
      def get(code, date, opts)
        require_relative "../aia"
        Bibliography.get code, date, opts
      end

      # @param xml [String]
      # @return [Relaton::Aia::ItemData]
      def from_xml(xml)
        require_relative "../aia"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Aia::ItemData]
      def from_yaml(yaml)
        require_relative "../aia"
        Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../aia"
        @grammar_hash ||= Aia.grammar_hash
      end

      def remove_index_file
        require_relative "../aia"
        Relaton::Index.find_or_create(:aia, url: true,
                                             file: "#{INDEXFILE}.yaml").remove_file
      end
    end
  end
end
