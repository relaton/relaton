# frozen_string_literal: true

module Relaton
  module Org
    module Schema
      # The SHACL shapes of a record: a node shape per class of the record and a
      # property shape per attribute, stating the datatype, the pattern, the
      # values the model and the schemes allow, the shape of a nested record and
      # whether a record must state the attribute.
      module Shacl
        SHAPE_PREFIX = "shape:"

        class << self
          #
          # The shapes of the record as Turtle
          #
          # @param table [Relaton::Org::Schema::Table]
          # @return [String]
          def render(table = Table.new)
            graph = Graph.new(table.prefixes)
            table.classes.each { |row| node_shape(graph, table, row) }
            graph.to_turtle
          end

          private

          # @return [String] the term of the node shape of a class
          def shape_term(row)
            "#{SHAPE_PREFIX}#{row.local_name}"
          end

          def node_shape(graph, table, row)
            shape = shape_term(row)
            graph.add(shape, "rdf:type", "sh:NodeShape")
            graph.add(shape, "sh:targetClass", row.term)
            row.attributes.each do |attribute|
              property_shape(graph, table, shape, attribute)
            end
          end

          def property_shape(graph, table, shape, attribute)
            property = [shape, attribute.name].join("_")
            graph.add(shape, "sh:property", property)
            graph.add(property, "rdf:type", "sh:PropertyShape")
            graph.add(property, "sh:path", attribute.term)
            graph.add(property, "sh:name", Graph.quote(attribute.name))
            describe(graph, property, attribute)
            constraints(graph, table, property, attribute)
          end

          def describe(graph, property, attribute)
            return unless attribute.note

            graph.add(property, "sh:description", Graph.quote(attribute.note))
          end

          def constraints(graph, table, property, attribute)
            constrain_node(graph, table, property, attribute)
            constrain_datatype(graph, property, attribute)
            constrain_pattern(graph, property, attribute)
            constrain_values(graph, property, attribute)
            constrain_count(graph, property, attribute)
          end

          # A nested record is constrained by the shape of its own class
          def constrain_node(graph, table, property, attribute)
            return unless Table.model?(attribute.type)

            graph.add(property, "sh:node",
                      shape_term(table.class_row(attribute.type)))
          end

          # A primitive is stated as its datatype; a date, which is a year, a
          # date or a date and a time, as a choice of them
          def constrain_datatype(graph, property, attribute)
            datatypes = attribute.datatypes
            return if datatypes.empty?

            if datatypes.one?
              graph.add(property, "sh:datatype", datatypes.first)
            else
              graph.add(property, "sh:or", datatype_choice(graph, datatypes))
            end
          end

          def datatype_choice(graph, datatypes)
            graph.list(datatypes.map do |datatype|
              member = graph.blank
              graph.add(member, "sh:datatype", datatype)
              member
            end)
          end

          def constrain_pattern(graph, property, attribute)
            return unless attribute.pattern

            graph.add(property, "sh:pattern",
                      Graph.quote(Schema.pattern(attribute.pattern)))
          end

          def constrain_values(graph, property, attribute)
            values = attribute.scheme ? Schemes.shared(attribute.scheme) : []
            values += attribute.values
            return if values.empty?

            graph.add(property, "sh:in",
                      graph.list(values.map { |value| Graph.quote(value) }))
          end

          def constrain_count(graph, property, attribute)
            graph.add(property, "sh:minCount", 1) if attribute.required?
            graph.add(property, "sh:maxCount", 1) unless attribute.collection?
          end
        end
      end
    end
  end
end
