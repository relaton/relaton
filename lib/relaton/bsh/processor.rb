require_relative "../core/processor"

module Relaton
  module Bsh
    class Processor < Core::Processor
      attr_reader :idtype

      def initialize
        @short = :relaton_bsh
        @prefix = "BSH"
        @defaultprefix = %r{^BSH\s}
        @idtype = "BSH"
        @pubid_flavor = :Bsh
      end

      def get(code, date, opts)
        require_relative "../bsh"
        Bibliography.get(code, date, opts)
      end

      def from_xml(xml)
        require_relative "../bsh"
        Item.from_xml xml
      end

      def from_yaml(yaml)
        require_relative "../bsh"
        Item.from_yaml yaml
      end

      def grammar_hash
        require_relative "../bsh"
        Relaton::Bsh.grammar_hash
      end

      def remove_index_file
        require_relative "../bsh"
        Relaton::Index.find_or_create(
          :bsh, url: true, file: "#{INDEXFILE}.yaml"
        ).remove_file
      end
    end
  end
end
