# frozen_string_literal: true

require "fileutils"
require "lutaml/model"

require_relative "../shareable"

module Relaton
  module Org
    # Generates what a consumer validates a record with and expands a record
    # with, from the record's models and one table of alignments in data
    # (alignments.yaml): the SHACL shapes, the JSON Schema, the OWL ontology and
    # the JSON-LD context. Nothing here knows an attribute: a class, an
    # attribute, a vocabulary or an alignment joins the table, and the
    # generators read it. Generation is deterministic — the same models and the
    # same table give the same bytes — so `rake org:generate` rewrites
    # generated/ only when the models or the table moved, and the suite fails
    # while the two disagree.
    #
    #   Relaton::Org::Schema.generate   # the four artifacts, by file name
    #   Relaton::Org::Schema.stale      # the ones the repository holds stale
    module Schema
      DIR = Relaton::Shareable.deep_freeze(File.expand_path("generated", __dir__))
      TABLE = Relaton::Shareable.deep_freeze(File.expand_path("alignments.yaml", __dir__))

      autoload :Table, "relaton/org/schema/table"
      autoload :Graph, "relaton/org/schema/graph"
      autoload :List, "relaton/org/schema/graph"
      autoload :Shacl, "relaton/org/schema/shacl"
      autoload :Owl, "relaton/org/schema/owl"
      autoload :JsonSchema, "relaton/org/schema/json_schema"
      autoload :Context, "relaton/org/schema/context"

      class << self
        #
        # The generated files by name, with what writes each
        #
        # @return [Hash{String => Module}]
        def artifacts
          {
            "unit.shacl.ttl" => Shacl,
            "unit.schema.json" => JsonSchema,
            "unit.owl.ttl" => Owl,
            "unit.context.jsonld" => Context,
          }
        end

        #
        # Every artifact, generated from the models and the table
        #
        # @return [Hash{String => String}] the artifacts by file name
        def generate
          table = Table.new
          artifacts.transform_values { |writer| writer.render(table) }
        end

        #
        # Write the artifacts into the directory the repository keeps them in
        #
        # @param dir [String] defaults to the committed generated/ directory
        # @return [Hash{String => String}] the artifacts by file name
        def write(dir = DIR)
          FileUtils.mkdir_p(dir)
          generate.each do |name, content|
            File.write(File.join(dir, name), content, encoding: "UTF-8")
          end
        end

        #
        # The artifacts the directory holds stale, or does not hold
        #
        # @param dir [String]
        # @return [Array<String>]
        def stale(dir = DIR)
          generate.filter_map do |name, content|
            path = File.join(dir, name)
            name unless File.exist?(path) &&
              File.read(path, encoding: "UTF-8") == content
          end
        end

        #
        # A model's pattern as the shapes and the schema state it: XPath and
        # ECMAScript anchor with ^ and $, not with \A and \z
        #
        # @param regexp [Regexp]
        # @return [String]
        def pattern(regexp)
          regexp.source.gsub("\\A", "^").gsub("\\z", "$")
        end
      end
    end
  end
end
