# frozen_string_literal: true

require "yaml"
require_relative "../context"

require_relative "../shareable"

module Relaton
  module Org
    # The vocabularies of the unit record as versioned schemes. Each YAML file
    # under schemes/ is one scheme: a version, its shared values, and per body
    # its own terms mapped to a shared value (exclusions.yaml: the rows that are
    # not units, mapped to the class that says why). The files are read once. A
    # body, a term or a shared value is added by adding data, never by changing
    # code.
    #
    #   Relaton::Org::Schemes.resolve(:kinds, "cie",
    #                                 "Joint Technical Committee")
    #   # => "joint-technical-committee"
    #   Relaton::Org::Schemes.resolve(:status, "ietf", "BOF Concluded")
    #   # => "abandoned"
    #   Relaton::Org::Schemes.resolve(:kinds, "iso", "Working Party")
    #   # => #<Relaton::Org::Schemes::Diagnostic ...>
    #   Relaton::Org::Schemes.broader("technical-committee")
    #   # => "committee"
    #   Relaton::Org::Schemes.kind_closure("committee")
    #   # => ["committee", "technical-committee", ...]
    module Schemes
      DIR = Relaton::Shareable.deep_freeze(File.expand_path("schemes", __dir__))

      # A term no scheme knows, with where it was met (body, term, the caller's
      # position) and where it was looked for (scheme, version, file).
      Diagnostic = Struct.new(:scheme, :body, :term, :at, :version, :source,
                              keyword_init: true) do
        def to_s
          position = at ? " at #{at}" : ""
          "#{scheme} v#{version} (#{source}): #{body} has no shared value " \
            "for #{term.inspect}#{position}"
        end
      end

      class << self
        #
        # The schemes present in the data directory
        #
        # @return [Array<Symbol>]
        def schemes
          data.keys
        end

        #
        # The version of a scheme's data
        #
        # @param scheme [Symbol]
        # @return [Integer]
        def version(scheme)
          data.fetch(scheme).fetch("version")
        end

        #
        # The bodies a scheme holds terms for
        #
        # @param scheme [Symbol]
        # @return [Array<String>]
        def bodies(scheme)
          data.fetch(scheme).fetch("bodies").keys
        end

        #
        # The shared values of a scheme: the concepts of kinds, the classes of
        # the exclusions, the values of every other vocabulary
        #
        # @param scheme [Symbol]
        # @return [Array<String>]
        def shared(scheme)
          doc = data.fetch(scheme)
          return doc["classes"].keys if doc.key?("classes")

          doc.key?("concepts") ? doc["concepts"].keys : list(doc["values"])
        end

        #
        # The definition a scheme gives a shared value, where it gives one
        #
        # @param scheme [Symbol]
        # @param value [String]
        # @return [String, nil]
        def definition(scheme, value)
          doc = data.fetch(scheme)
          values = doc["values"] || doc["classes"]
          values.is_a?(Hash) ? values[value] : nil
        end

        #
        # The shared value for a body's own term, matched by the term or by an
        # abbreviation the body prints beside it, whatever the case; a
        # positioned diagnostic when the scheme does not know the term
        #
        # @param scheme [Symbol]
        # @param body [String]
        # @param term [String]
        # @param at [String, nil] where the caller met the term
        # @return [String, Relaton::Org::Schemes::Diagnostic]
        def resolve(scheme, body, term, at: nil)
          row = index(scheme).dig(body.to_s, term.to_s.downcase)
          (row && row["shared"]) || unknown(scheme, body, term, at)
        end

        #
        # Whether a scheme knows a term for a body
        #
        # @param scheme [Symbol]
        # @param body [String]
        # @param term [String]
        # @return [Boolean]
        def known?(scheme, body, term)
          !resolve(scheme, body, term).is_a?(Diagnostic)
        end

        #
        # The families of kinds with the durations each family allows
        #
        # @return [Hash{String => String, Array<String>}]
        def families
          data.fetch(:kinds).fetch("families")
        end

        #
        # Every duration a kind of unit can have, as the families of kinds
        # state them
        #
        # @return [Array<String>]
        def durations
          families.values.flatten.uniq
        end

        #
        # Every shared concept of kinds
        #
        # @return [Array<String>]
        def concepts
          data.fetch(:kinds).fetch("concepts").keys
        end

        #
        # The family a concept belongs to
        #
        # @param concept [String]
        # @return [String, nil]
        def family_of(concept)
          concepts_data.dig(concept.to_s, "family")
        end

        #
        # The duration of a concept: its own where it states one, else its
        # family's where the family allows one; nil where neither is stated
        #
        # @param concept [String]
        # @return [String, nil]
        def duration_of(concept)
          entry = concepts_data[concept.to_s]
          return nil unless entry

          family_duration = families[entry["family"]]
          entry["duration"] || scalar(family_duration)
        end

        #
        # The duration of a kind of unit of a body, which every record reads:
        # the duration its own term states where the term row states one, and
        # the duration of the concept the term maps to where it states none.
        # The duration belongs to the concept; a body that differs from it in
        # its own words states the duration on its term.
        #
        # @param body [String]
        # @param term [String]
        # @return [String, nil]
        def duration_of_term(body, term)
          row = index(:kinds).dig(body.to_s, term.to_s.downcase)
          (row && row["duration"]) || duration_of(row && row["shared"])
        end

        #
        # The concepts a family generalizes to
        #
        # @param family [String]
        # @return [Array<String>]
        def descendants(family)
          concepts.select { |concept| family_of(concept) == family.to_s }
        end

        #
        # The concept a concept is a kind of, where the scheme states one: the
        # catch-all a specific committee or board concept is narrower than
        #
        # @param concept [String]
        # @return [String, nil]
        def broader(concept)
          concepts_data.dig(concept.to_s, "broader")
        end

        #
        # The concepts that state a concept as their broader
        #
        # @param concept [String]
        # @return [Array<String>]
        def narrower(concept)
          concepts.select { |candidate| broader(candidate) == concept.to_s }
        end

        #
        # The concepts a query for a concept matches: a family answers every
        # concept of the family, as the family relation always has, and a
        # concept answers itself and every concept narrower than it through the
        # broader relation. A value the scheme does not hold answers nothing.
        #
        # @param concept [String]
        # @return [Array<String>]
        def kind_closure(concept)
          key = concept.to_s
          closure = Relaton::Context.current.fetch(:org_schemes_kind_closure) { {} }
          closure[key] ||= kind_closure_of(key)
        end

        #
        # The identifier schemes a body's units are named by, each with its
        # notations and the forms of its positional notations
        #
        # @param body [String]
        # @return [Array<Hash>]
        def identifier_schemes(body)
          data.fetch(:identifier_schemes).fetch("bodies").fetch(body.to_s)
        end

        #
        # The classes of rows that are not units, each with the reason it gives
        #
        # @return [Hash{String => String}]
        def exclusion_classes
          data.fetch(:exclusions)["classes"]
        end

        #
        # The rows of a body that are not units, each with its class
        #
        # @param body [String]
        # @return [Array<Hash>]
        def exclusions(body)
          data.fetch(:exclusions)["bodies"].fetch(body.to_s, [])
        end

        #
        # The class a body's row is excluded under; nil when the row is not
        # excluded
        #
        # @param body [String]
        # @param term [String]
        # @return [String, nil]
        def exclusion(body, term)
          row = exclusions_index.dig(body.to_s, term.to_s.downcase)
          row && row["class"]
        end

        #
        # Whether a body's row is a row that is not a unit
        #
        # @param body [String]
        # @param term [String]
        # @return [Boolean]
        def excluded?(body, term)
          !exclusion(body, term).nil?
        end

        # Drop this Ractor's copies of the scheme tables and their indexes
        # (the spec seam). They are Relaton::Context slots: a module ivar
        # raises Ractor::IsolationError in a worker (docs/ractor.md).
        def reset!
          %i[org_schemes_data org_schemes_kind_closure org_schemes_index
             org_schemes_exclusions_index].each do |slot|
            Relaton::Context.current.reset(slot)
          end
        end

        private

        def data
          Relaton::Context.current.fetch(:org_schemes_data) do
            Dir[File.join(DIR, "*.yaml")].to_h do |path|
              [File.basename(path, ".yaml").to_sym,
               YAML.safe_load(File.read(path, encoding: "UTF-8"))]
            end
          end
        end

        def concepts_data
          data.fetch(:kinds).fetch("concepts")
        end

        # The closure of a value the kinds scheme holds: a family answers its
        # concepts, and a concept answers itself and the concepts narrower than
        # it. A value the scheme does not hold answers nothing.
        def kind_closure_of(concept)
          return descendants(concept) if families.key?(concept)
          return [] unless concepts.include?(concept)

          closure = []
          add_with_narrower(concept, closure)
          closure
        end

        # The concept and, below it, every concept narrower than it, each once
        def add_with_narrower(concept, closure)
          return if closure.include?(concept)

          closure << concept
          narrower(concept).each { |child| add_with_narrower(child, closure) }
        end

        def source(scheme)
          "relaton/org/schemes/#{scheme}.yaml"
        end

        def list(values)
          values.is_a?(Hash) ? values.keys : values
        end

        def scalar(value)
          value if value.is_a?(String)
        end

        def unknown(scheme, body, term, at)
          Diagnostic.new(scheme: scheme, body: body.to_s, term: term.to_s,
                         at: at, version: version(scheme),
                         source: source(scheme))
        end

        def index(scheme)
          indexes = Relaton::Context.current.fetch(:org_schemes_index) { {} }
          indexes[scheme] ||= build_index(data.fetch(scheme)["bodies"])
        end

        def exclusions_index
          Relaton::Context.current.fetch(:org_schemes_exclusions_index) do
            build_index(data.fetch(:exclusions)["bodies"])
          end
        end

        # The rows of a scheme by the body and the term each is stated by, so
        # that a lookup reads whatever the row states beside the value it is
        # asked for
        def build_index(bodies)
          bodies.transform_values do |entries|
            entries.each_with_object({}) do |entry, terms|
              index_entry(entry, terms)
            end
          end
        end

        def index_entry(entry, terms)
          return unless entry["term"]

          terms_of(entry).each do |term|
            terms[term.downcase] ||= entry
          end
        end

        def terms_of(entry)
          [entry["term"]] + entry.fetch("abbreviations", [])
        end
      end
    end
  end
end
