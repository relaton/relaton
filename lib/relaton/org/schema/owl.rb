# frozen_string_literal: true

module Relaton
  module Org
    module Schema
      # The ontology of the record as Turtle: a class for every class of the
      # record with the vocabulary classes it is a kind of, and a property for
      # every term, stated on the classes that declare it, taking what the model
      # lets it take, and meaning the same as the vocabulary property the table
      # aligns it with.
      module Owl
        # How an alignment is stated, by the strength the table gives it
        ALIGNMENT = {
          equivalent: "owl:equivalentProperty",
          subproperty: "rdfs:subPropertyOf",
          related: "rdfs:seeAlso",
        }.freeze

        class << self
          #
          # The ontology as Turtle
          #
          # @param table [Relaton::Org::Schema::Table]
          # @return [String]
          def render(table = Table.new)
            graph = Graph.new(table.prefixes)
            ontology(graph, table)
            table.classes.each { |row| klass(graph, row) }
            table.rows.group_by(&:term).each do |term, rows|
              property(graph, table, term, rows)
            end
            graph.to_turtle
          end

          private

          def ontology(graph, table)
            ont = "<#{table.ontology.fetch('iri')}>"
            graph.add(ont, "rdf:type", "owl:Ontology")
            table.ontology.each do |name, text|
              next if name == "iri"

              graph.add(ont, "rdfs:#{name}", Graph.quote(text))
            end
          end

          def klass(graph, row)
            graph.add(row.term, "rdf:type", "owl:Class")
            row.subclass_of.each do |parent|
              graph.add(row.term, "rdfs:subClassOf", parent)
            end
            return unless row.label

            graph.add(row.term, "rdfs:label", Graph.quote(row.label))
          end

          # One property per term, stated on every class that declares it
          def property(graph, table, term, rows)
            graph.add(term, "rdf:type", property_type(rows))
            one_or_union(graph, term, "rdfs:domain",
                         rows.map(&:class_term).uniq)
            range(graph, table, term, rows)
            rows.each { |row| align(graph, term, row) }
          end

          def align(graph, term, row)
            row.aligned.each do |aligned|
              graph.add(term, ALIGNMENT.fetch(row.mapping), aligned)
            end
            return unless row.note

            graph.add(term, "rdfs:comment", Graph.quote(row.note))
          end

          # @return [String] whether the term holds a nested record or a value
          def property_type(rows)
            nested = rows.count { |row| Table.model?(row.type) }
            return "owl:ObjectProperty" if nested == rows.size
            return "owl:DatatypeProperty" if nested.zero?

            raise Relaton::Org::Error,
                  "#{rows.first.term} holds a nested record on " \
                  "#{rows.first.class_term} and a value elsewhere"
          end

          def range(graph, table, term, rows)
            ranges = rows.flat_map do |row|
              ranges_of(table, row)
            end.uniq
            one_or_union(graph, term, "rdfs:range", ranges)
          end

          # @return [Array<String>] what one attribute takes
          def ranges_of(table, row)
            return [table.class_row(row.type).term] if Table.model?(row.type)

            row.datatypes
          end

          # One value, or a union where the classes that share a term disagree
          def one_or_union(graph, subject, predicate, values)
            if values.one?
              graph.add(subject, predicate, values.first)
              return
            end

            union = graph.blank
            graph.add(union, "rdf:type", "owl:Class")
            graph.add(union, "owl:unionOf", graph.list(values.sort))
            graph.add(subject, predicate, union)
          end
        end
      end
    end
  end
end
