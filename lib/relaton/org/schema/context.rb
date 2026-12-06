# frozen_string_literal: true

require "json"

module Relaton
  module Org
    module Schema
      # The JSON-LD context of a record: the prefixes of the table, the term of
      # every class, and the term of every attribute — the vocabulary term it is
      # aligned with where it is aligned, and its own where it is not. The
      # attributes of a nested record sit in a context of their own, scoped to
      # the attribute that holds the record, so a key that means one thing on a
      # membership and another on a post keeps both.
      module Context
        class << self
          #
          # The context of the record as JSON
          #
          # @param table [Relaton::Org::Schema::Table]
          # @return [String]
          def render(table = Table.new)
            "#{JSON.pretty_generate('@context' => root(table))}\n"
          end

          private

          def root(table)
            terms = { "@version" => 1.1 }
            merge(terms, table.prefixes)
            table.classes.each do |row|
              merge(terms, row.local_name => row.term)
            end
            merge(terms, attributes(table, table.classes.first))
            terms
          end

          # @return [Hash] the terms of the attributes of one class
          def attributes(table, row)
            row.attributes.to_h do |attribute|
              [attribute.name, term(table, attribute)]
            end
          end

          def term(table, attribute)
            return attribute.rdf_term unless Table.model?(attribute.type)

            {
              "@id" => attribute.rdf_term,
              "@context" => attributes(table, table.class_row(attribute.type)),
            }
          end

          # A key that would take two terms is a fault of the table, not of the
          # record: the artifacts would expand it one way and say another
          def merge(terms, pairs)
            pairs.each do |key, value|
              if terms.key?(key) && terms[key] != value
                raise Relaton::Org::Error,
                      "the JSON-LD context gives #{key.inspect} two terms"
              end
              terms[key] = value
            end
            terms
          end
        end
      end
    end
  end
end
