require_relative "../core/processor"

module Relaton
  module Api
    # The API International flavor's processor. API owns the `API` prefix and
    # the Crossref prefix `10.1520` dataset; a joint `ANSI/API …` designation
    # still parses as `Pubid::Ansi` and routes to ANSI, whose co-publisher
    # fall-through asks this flavor.
    class Processor < Relaton::Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_api
        @prefix = "API"
        @defaultprefix = /^API\s/
        @idtype = "API"
        @datasets = %w[api-catalogue]
        @pubid_flavor = :Api
      end

      # @param code [String, Pubid::Api::Identifier] `API SPEC 5L`
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [Relaton::Api::ItemData, nil]
      def get(code, date, opts)
        require_relative "../api"
        Bibliography.get code, date, opts
      end

      # @param xml [String]
      # @return [Relaton::Api::ItemData]
      def from_xml(xml)
        require_relative "../api"
        Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Relaton::Api::ItemData]
      def from_yaml(yaml)
        require_relative "../api"
        Item.from_yaml yaml
      end

      # @return [String]
      def grammar_hash
        require_relative "../api"
        @grammar_hash ||= Api.grammar_hash
      end

      def remove_index_file
        require_relative "../api"
        Relaton::Index.find_or_create(:api, url: true,
                                            file: "#{INDEXFILE}.yaml").remove_file
      end
    end
  end
end
