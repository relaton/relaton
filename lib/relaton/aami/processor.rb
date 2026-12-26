require_relative "../core/processor"

module Relaton
  module Aami
    # The AAMI flavor's processor. AAMI owns the `AAMI` prefix and the Crossref
    # prefix `10.2345` dataset. A joint `ANSI/AAMI …` designation parses as
    # `Pubid::Ansi` and routes to ANSI, whose co-publisher fall-through asks this
    # flavor.
    class Processor < Relaton::Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_aami
        @prefix = "AAMI"
        @defaultprefix = /^AAMI\s/
        @idtype = "AAMI"
        @datasets = %w[aami-crossref]
        # `Pubid::Aami` is the other half of this flavor and lands separately
        # (relaton/relaton#951). Until it does, declaring the pubid flavor
        # would raise `NameError` out of `Core::Processor#prefixes` — which
        # `Registry#processors_by_prefix` calls on EVERY flavor, so one missing
        # grammar would take the whole registry's routing down with it. With no
        # pubid flavor the flavor falls back to its `AAMI` prefix (as a flavor
        # with no pubid backing does), `Db` keys its cache with the legacy
        # string key, and a reference answers "not found" instead of a raise.
        @pubid_flavor = :Aami if defined?(::Pubid::Aami)
      end

      # @param code [String, Pubid::Aami::Identifier] `AAMI TIR97:2019`
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Aami::ItemData, nil]
      def get(code, date, opts)
        require_relative "../aami"
        Bibliography.get code, date, opts
      end

      # @param xml [String]
      # @return [Relaton::Aami::ItemData]
      def from_xml(xml)
        require_relative "../aami"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Aami::ItemData]
      def from_yaml(yaml)
        require_relative "../aami"
        Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../aami"
        @grammar_hash ||= Aami.grammar_hash
      end

      def remove_index_file
        require_relative "../aami"
        Relaton::Index.find_or_create(:aami, url: true,
                                            file: "#{INDEXFILE}.yaml").remove_file
      end
    end
  end
end
