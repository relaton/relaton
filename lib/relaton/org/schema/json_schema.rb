# frozen_string_literal: true

require "json"

module Relaton
  module Org
    module Schema
      # The JSON Schema of a record: a definition per class of the record, with
      # the type, the pattern, the values the model and the schemes allow, the
      # definition of a nested record and the keys a record must state.
      module JsonSchema
        DIALECT = "https://json-schema.org/draft/2020-12/schema"

        # The JSON types of the datatypes the table states
        TYPES = {
          "xsd:string" => "string",
          "xsd:boolean" => "boolean",
          "xsd:integer" => "integer",
          "xsd:anyURI" => "string",
          "xsd:gYear" => "string",
          "xsd:date" => "string",
          "xsd:dateTime" => "string",
        }.freeze

        class << self
          #
          # The schema of the record as JSON
          #
          # @param table [Relaton::Org::Schema::Table]
          # @return [String]
          def render(table = Table.new)
            "#{JSON.pretty_generate(document(table))}\n"
          end

          private

          def document(table)
            ontology = table.ontology
            {
              "$schema" => DIALECT,
              "$id" => "#{ontology.fetch('iri')}/schema",
              "title" => ontology["label"],
              "$ref" => pointer(table.classes.first),
              "$defs" => table.classes.to_h do |row|
                [row.local_name, definition(table, row)]
              end,
            }
          end

          def definition(table, row)
            {
              "type" => "object",
              "properties" => row.attributes.to_h do |attribute|
                [attribute.name, property(table, attribute)]
              end,
              "required" => row.attributes.select(&:required?).map(&:name),
              "additionalProperties" => false,
            }
          end

          def property(table, attribute)
            schema = if Table.model?(attribute.type)
                       reference(table.class_row(attribute.type))
                     else
                       value(attribute)
                     end
            return schema unless attribute.collection?

            { "type" => "array", "items" => schema }
          end

          def reference(row)
            { "$ref" => pointer(row) }
          end

          # @return [String] where a definition sits in the schema
          def pointer(row)
            "#/$defs/#{row.local_name}"
          end

          def value(attribute)
            { "type" => types(attribute) }
              .merge(format_of(attribute), pattern_of(attribute))
              .merge(enum_of(attribute))
          end

          def format_of(attribute)
            return {} unless attribute.datatypes.include?("xsd:anyURI")

            { "format" => "uri" }
          end

          def pattern_of(attribute)
            return {} unless attribute.pattern

            { "pattern" => Schema.pattern(attribute.pattern) }
          end

          def enum_of(attribute)
            values = attribute.values + enumerated_values(attribute)
            values.empty? ? {} : { "enum" => values }
          end

          # @return [String, Array<String>] one JSON type, or the types a date
          #   stated at several precisions takes
          def types(attribute)
            types = attribute.datatypes.map do |datatype|
              TYPES.fetch(datatype)
            end.uniq
            types.one? ? types.first : types
          end

          # @return [Array<String>] the values a scheme or the table holds
          def enumerated_values(attribute)
            return attribute.enumerated unless attribute.scheme

            Schemes.shared(attribute.scheme)
          end
        end
      end
    end
  end
end
