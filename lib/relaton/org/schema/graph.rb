# frozen_string_literal: true

module Relaton
  module Org
    module Schema
      # An RDF collection of items, as the shapes and the ontology state a
      # choice or an enumeration.
      class List
        attr_reader :items

        # @param items [Array<String>] the members, each already in Turtle form
        def initialize(items)
          @items = items
        end

        def to_s
          "( #{items.join(' ')} )"
        end
      end

      # The triples of an artifact in the prefixes of the table, rendered as
      # Turtle with every subject, predicate and object in a fixed order: the
      # same models and the same table give the same bytes, so regenerating the
      # artifacts leaves them as they are.
      class Graph
        #
        # A string as a Turtle literal
        #
        # @param value [String]
        # @return [String]
        def self.quote(value)
          escaped = value.gsub(/["\\\n\r]/) do |char|
            { '"' => '\\"', "\\" => "\\\\", "\n" => "\\n", "\r" => "\\r" }[char]
          end
          "\"#{escaped}\""
        end

        # @param prefixes [Hash{String => String}] the prefixes of the table
        def initialize(prefixes)
          @prefixes = prefixes
          @triples = []
          @blanks = 0
        end

        #
        # A triple; the object is a term, a literal, a count or a list
        #
        # @param subject [String]
        # @param predicate [String]
        # @param object [String, Integer, List]
        # @return [self]
        def add(subject, predicate, object)
          @triples << [subject, predicate, object]
          self
        end

        #
        # A blank node not yet used, for a shape or a union that has no term
        #
        # @return [String]
        def blank
          @blanks += 1
          format("_:b%02d", @blanks)
        end

        #
        # An RDF collection, as the shapes and the ontology state a choice or an
        # enumeration
        #
        # @param items [Array<String>] the members, each already in Turtle form
        # @return [Relaton::Org::Schema::List]
        def list(items)
          List.new(items)
        end

        #
        # The graph as Turtle
        #
        # @return [String]
        def to_turtle
          [*prefix_declarations, *blocks].join("\n")
        end

        private

        def prefix_declarations
          @prefixes.keys.sort.map do |prefix|
            "@prefix #{prefix}: <#{@prefixes[prefix]}> ."
          end
        end

        def blocks
          grouped.keys.sort.map { |subject| block(subject, grouped[subject]) }
        end

        # @return [Hash{String => Array<Array>}] the triples of each subject
        def grouped
          @triples.group_by { |subject, _, _| subject }
        end

        def block(subject, triples)
          clauses = triples.sort_by do |_, predicate, object|
            [predicate, object.to_s]
          end
            .map { |_, predicate, object| "    #{predicate} #{object}" }
          "#{subject}\n#{clauses.join(" ;\n")} ."
        end
      end
    end
  end
end
