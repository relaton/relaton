require_relative "../core/processor"

module Relaton
  module Doi
    class Processor < Core::Processor
      attr_reader :idtype

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :relaton_doi
        @prefix = "DOI"
        @pubid_identifier = :Doi # Db cache key
        @defaultprefix = %r{^doi:}
        @idtype = "DOI"
      end

      # @param code [String] DOI
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [RelatonBib::BibliographicItem]
      def get(code, _date, _opts)
        require_relative "../doi"
        Doi.get(code)
      end

      #
      # @param [String] source source name
      # @param [Hash] opts
      # @option opts [String] :output directory to output documents
      # @option opts [String] :format
      #
      def fetch_data(_source, _opts)
        Util.info "This processor does not support fetching data by source name. Use `get` method with DOI instead."
      end

      # @param xml [String]
      # @return [Bib::ItemData]
      def from_xml(xml)
        require_relative "../doi"
        Bib::Item.from_xml xml
      end

      # @param yaml [String]
      # @return [Bib::ItemData]
      def from_yaml(yaml)
        require_relative "../doi"
        Bib::Item.from_yaml yaml
      end

      # Returns hash of XML grammar
      # @return [String]
      def grammar_hash
        require_relative "../doi"
        @grammar_hash ||= ::Relaton::Doi.grammar_hash
      end

      # The DOI is one remote identity however it is spelled (relaton#910):
      # the key the shared cache holds it under, agreed with the server.
      #
      # @param ref [String] the reference, a docid or a cache key
      # @return [String, nil] `doi:<doi>`; nil for a reference that is not a DOI
      def remote_key(ref)
        require_relative "key"
        Key.key ref
      end

      def remove_index_file
        require_relative "../doi" # defines Util — needed when called cold
        Util.info "This processor does not support index file. No action taken."
      end

      # Returns number of threads
      # @return [Integer]
      def threads = 2
    end
  end
end
