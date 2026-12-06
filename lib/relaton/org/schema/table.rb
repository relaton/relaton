# frozen_string_literal: true

require "yaml"

module Relaton
  module Org
    module Schema
      # The alignment of the record's classes and attributes to the vocabularies
      # their facts mean the same as, read once from alignments.yaml and joined
      # onto the models: every class reachable from the record, with its
      # attributes in the order it declares them. A class, an attribute or a
      # vocabulary joins the table, never the generators that read it.
      class Table
        # The prefix a term takes where the table gives none
        DEFAULT_PREFIX = "rel:"

        # The datatypes of the model's own primitive types. A type that is not
        # here states its datatype in its row, as a range.
        DATATYPES = {
          Lutaml::Model::Type::String => "xsd:string",
          Lutaml::Model::Type::Boolean => "xsd:boolean",
        }.freeze

        # One attribute of one class, as the artifacts state it
        Row = Struct.new(:klass, :class_term, :attribute, :name, :options,
                         keyword_init: true) do
          # @return [String] the term the attribute is emitted as
          def term
            options.fetch("as") { "#{Table::DEFAULT_PREFIX}#{name}" }
          end

          # @return [Array<String>] the vocabulary terms the attribute carries,
          #   the strongest first
          def aligned
            Array(options["aligned"])
          end

          # @return [Symbol] how strong the alignment is
          def mapping
            (options["mapping"] || "related").to_sym
          end

          # @return [Array<String>] the datatypes of an attribute whose model
          #   type does not say them
          def range
            Array(options["range"])
          end

          # @return [Array<String>] the XSD datatypes the attribute takes: none
          #   where the attribute holds a nested record
          def datatypes
            return [] if Table.model?(type)
            return range unless range.empty?

            [Table::DATATYPES.fetch(type) do
              raise Relaton::Org::Error,
                    "#{klass.name}##{name} is a #{type} with no range given"
            end]
          end

          # @return [Boolean] whether a record must state the attribute
          def required?
            options.fetch("required", false)
          end

          # @return [Symbol, nil] the scheme whose shared values are the
          #   attribute's values
          def scheme
            options["scheme"]&.to_sym
          end

          # @return [String, nil] a constraint the artifacts state beside the
          #   term
          def note
            options["note"]
          end

          # @return [Array<String>] the values the table states, where no scheme
          #   of Relaton::Org::Schemes holds them
          def enumerated
            Array(options["values"])
          end

          # @return [String] the term the attribute carries in RDF: the term the
          #   table gives the context, else the vocabulary term it is aligned
          #   with, else its own
          def rdf_term
            options["context"] || aligned.first || term
          end

          # @return [Boolean] whether the attribute holds several values
          def collection?
            attribute.collection?
          end

          # @return [Class] the type the model declares
          def type
            attribute.type
          end

          # @return [Array<String>] the values the model itself allows
          def values
            attribute.enum_values
          end

          # @return [Regexp, nil] the pattern the model declares
          def pattern
            attribute.pattern
          end
        end

        # One class of the record, with its attributes in the order it
        # declares them
        ClassRow = Struct.new(:klass, :options, :attributes,
                              keyword_init: true) do
          # @return [String] the term the class is emitted as
          def term
            options.fetch("as")
          end

          # @return [String] the local name of the term
          def local_name
            term.split(":").last
          end

          # @return [Array<String>] the vocabulary classes it is a kind of
          def subclass_of
            Array(options["subclass_of"])
          end

          # @return [String, nil] what the class is, in a line
          def label
            options["label"]
          end
        end

        # @param root [Class] the record, walked for the classes it composes
        # @param data [Hash] the table as read
        def initialize(root: Relaton::Org::Unit, data: self.class.load)
          @prefixes = data.fetch("prefixes")
          @data = data
          @classes = walk(root, [])
          @by_class = @classes.to_h { |row| [row.klass, row] }
        end

        #
        # The table as alignments.yaml states it
        #
        # @return [Hash]
        def self.load
          YAML.safe_load(File.read(Schema::TABLE, encoding: "UTF-8"))
        end

        # @return [Hash{String => String}] the prefixes a term is written in
        attr_reader :prefixes

        #
        # The ontology the artifacts describe, as the table states it: its IRI,
        # its label and what it says of itself
        #
        # @return [Hash]
        def ontology
          @data.fetch("ontology")
        end

        #
        # The classes of the record, each once, in the order the record composes
        # them
        #
        # @return [Array<Relaton::Org::Schema::Table::ClassRow>]
        def classes
          @classes
        end

        #
        # The rows of every attribute of every class
        #
        # @return [Array<Relaton::Org::Schema::Table::Row>]
        def rows
          @classes.flat_map(&:attributes)
        end

        #
        # The row of a class of the record
        #
        # @param klass [Class]
        # @return [Relaton::Org::Schema::Table::ClassRow]
        def class_row(klass)
          @by_class.fetch(klass)
        end

        #
        # The row of one attribute of one class
        #
        # @param klass [Class]
        # @param name [String] the key a record states the attribute as
        # @return [Relaton::Org::Schema::Table::Row]
        def row_for(klass, name)
          class_row(klass).attributes.find { |row| row.name == name.to_s } ||
            raise(Relaton::Org::Error,
                  "#{klass.name} has no attribute #{name.inspect}")
        end

        #
        # The IRI of a term as the table writes it
        #
        # @param term [String] a prefixed name, or an IRI in angle brackets
        # @return [String]
        def expand(term)
          return term[1..-2] if term.start_with?("<")

          prefix, _, local = term.partition(":")
          "#{prefixes.fetch(prefix) do
            raise Relaton::Org::Error,
                  "#{Schema::TABLE} names the unknown prefix #{prefix.inspect}"
          end}#{local}"
        end

        #
        # Whether the type of an attribute is a class of the record
        #
        # @param type [Class]
        # @return [Boolean]
        def self.model?(type)
          type.is_a?(Class) && type < Lutaml::Model::Serializable
        end

        private

        def walk(klass, into)
          return into if into.any? { |row| row.klass == klass }

          into << build_class_row(klass)
          klass.attributes.each_value do |attribute|
            walk(attribute.type, into) if self.class.model?(attribute.type)
          end
          into
        end

        def build_class_row(klass)
          options = class_options(klass)
          ClassRow.new(klass: klass, options: options,
                       attributes: attribute_rows(klass, options))
        end

        def class_options(klass)
          options = @data.fetch("classes")[klass.name]
          unless options
            raise Relaton::Org::Error,
                  "#{Schema::TABLE} has no row for #{klass.name}"
          end

          options
        end

        # A row is named by the key a record states the attribute as, which is
        # what the artifacts emit
        def attribute_rows(klass, options)
          rows = options["attributes"] || {}
          attributes = serialized_attributes(klass)
          refuse_stale(klass, rows, attributes)
          attributes.map do |key, attribute|
            Row.new(klass: klass, class_term: options.fetch("as"),
                    attribute: attribute, name: key, options: rows[key] || {})
          end
        end

        # @return [Hash{String => Attribute}] the attributes by the key each
        #   is stated as
        def serialized_attributes(klass)
          klass.attributes.to_h do |name, attribute|
            [serialized_name(klass, name), attribute]
          end
        end

        # A table that gives a class an attribute it does not declare is stale
        def refuse_stale(klass, rows, attributes)
          stale = rows.keys - attributes.keys
          return if stale.empty?

          raise Relaton::Org::Error,
                "#{Schema::TABLE} gives #{klass.name} attributes it does not " \
                "declare: #{stale.join(', ')}"
        end

        def serialized_name(klass, name)
          rule = klass.mappings[:hash]&.find_by_to(name)
          rule ? rule.name.to_s : name.to_s
        end
      end
    end
  end
end
