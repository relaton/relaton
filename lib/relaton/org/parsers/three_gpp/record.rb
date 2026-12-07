# frozen_string_literal: true

require "uri"

module Relaton
  module Org
    module Parsers
      class ThreeGpp
        # One group of a page as a unit record. The site states a unit's
        # designation, its title, the TSG it is under and the officers it has,
        # and dates every term of every post and the closure of a closed group,
        # so those carry an interval and the rest carries none: a fact the site
        # dates not is a fact that still holds.
        class Record
          # The body every unit of the site is a unit of, by its site
          SDO = { ref: "https://www.3gpp.org", name: "3GPP" }.freeze

          # The register URIs the parser mints: one per unit from the acronym
          # the site gives it, stable across snapshots, and one for the body
          # itself, which the register holds as an organization and not as a
          # unit
          UNITS = "https://relaton.org/units/3gpp/%<acronym>s"
          ORGANIZATION = "https://relaton.org/orgs/3gpp"

          # The row's field for each notation of a unit that one scheme holds
          # whatever its kind, by the scheme the identifier_schemes scheme
          # gives it: the code the officials page names the group by, and the
          # key its URL states
          IDENTIFIERS = { "code" => CODE, "urlCode" => URL_CODE }.freeze

          # The scheme that holds the acronym of a unit, by the term the kinds
          # scheme holds for its kind. A TSG's acronym is a notation the
          # identifier schemes hold; no scheme holds the acronym of a working
          # group, of the board or of the secretariat, so the register URI and
          # the abbreviation carry it and no identifier does
          ACRONYM_SCHEMES = { "Technical Specification Group" => TSG }.freeze

          # The terms the event_types scheme holds for the event of a closure,
          # by whether the page states where the work of the group went
          TRANSFER = "work transfer"
          CLOSURE = "closure"

          #
          # @param row [Hash] one group of a page
          # @param reading [Relaton::Org::Parsers::ThreeGpp::Snapshot::Reading]
          #   the page the group was read from
          # @param snapshot [Relaton::Org::Parsers::ThreeGpp::Snapshot] the
          #   reading the record was read from
          def initialize(row, reading:, snapshot:)
            @row = row
            @reading = reading
            @snapshot = snapshot
          end

          #
          # The record as a unit record
          #
          # @return [Relaton::Org::Unit]
          def unit
            Unit.new(
              id: id, sdo: Unit::Agent.new(**SDO), kind: kind,
              identifiers: identifiers, names: names,
              abbreviations: abbreviations, status: status,
              parents: parents, posts: posts, events: events, sources: sources
            )
          end

          private

          attr_reader :row, :reading, :snapshot

          #
          # The register URI of the unit, from the acronym the site gives it.
          # A space is not a character a URI holds, so the acronym of a group
          # the site writes with one is carried encoded
          #
          # @return [String]
          def id
            unit_id_of(row["acronym"])
          end

          def kind
            shared = shared_of(:kinds, row["kind"])
            Unit::Kind.new(
              scheme: SCHEME, concept: row["kind"], shared: shared,
              duration: Schemes.duration_of_term(SCHEME, row["kind"])
            )
          end

          def identifiers
            notations.filter_map do |notation, scheme|
              identifier_of(notation, scheme)
            end
          end

          # Each notation the row states, with the scheme that holds it: the
          # acronym where the kind of the unit has a scheme for it, then the
          # code and the key of its URL
          def notations
            [[row["acronym"], ACRONYM_SCHEMES[row["kind"]]]] +
              IDENTIFIERS.map { |field, scheme| [row[field], scheme] }
          end

          # An identifier where the row states a notation and a scheme holds
          # it, and none where it states the one and no scheme holds the other
          def identifier_of(notation, scheme)
            return nil unless notation && scheme

            Unit::Identifier.new(
              scheme: scheme, notation: notation,
              canonical: identifier_scheme(scheme)["canonical"]
            )
          end

          def identifier_scheme(name)
            Schemes.identifier_schemes(SCHEME)
              .find { |entry| entry["scheme"] == name }
          end

          # The title the page gives the group, in English
          def names
            [Unit::Name.new(language: "en", text: row["name"])]
          end

          # The acronym the site names the group by, which no scheme of the
          # identifier schemes holds for a working group, a board or a
          # secretariat
          def abbreviations
            [Unit::Name.new(language: "en", text: row["acronym"])]
          end

          # One assignment, from the word the page states for the groups it
          # lists: the page of the closed groups states Closed for every group
          # on it, and the pages that list the groups at work state no word, so
          # a unit they list is active. The page dates a closure where it
          # dates one, and dates nothing else
          def status
            [Unit::StatusAssignment.new(
              status: stated_status, valid: validity_of_closure,
              source: snapshot.source_of(reading), certainty: STATED
            )]
          end

          def stated_status
            reading.status ? shared_of(:status, reading.status) : ACTIVE
          end

          def validity_of_closure
            date = closure && closure["date"]
            date ? Unit::Validity.new(from: date) : nil
          end

          # The TSG a working group is under, and the body itself, held as an
          # organization, for a TSG, the board and the secretariat, which the
          # site lists under no unit
          def parents
            return [parentage_of(row["parent"])] if row["parent"]

            [parentage_of_body]
          end

          def parentage_of(acronym)
            Unit::Parentage.new(unit: unit_ref_of(acronym))
          end

          def parentage_of_body
            Unit::Parentage.new(
              organization: Unit::Agent.new(ref: ORGANIZATION,
                                            abbreviation: "3GPP"),
            )
          end

          # One post per officer the history of the group states, in the order
          # the page states them: the position through the member_roles scheme,
          # the officer by name, and the term from the two dates the page gives
          def posts
            officials.map { |official| post_of(official) }
          end

          def officials
            history ? history.rows : []
          end

          def post_of(official)
            Unit::Post.new(
              role: shared_of(:member_roles, official["position"]),
              holder: Unit::Agent.new(name: official["name"]),
              term: Unit::Validity.new(from: official["elected"],
                                       to: ended_of(official)),
            )
          end

          # The date the term of a post ended, and none where the page writes
          # (current): the term is open and the record dates no end of it
          def ended_of(official)
            official["ended"] == CURRENT ? nil : official["ended"]
          end

          # The event of a closure where the page states one: the transfer of
          # the work where it states where the work went, and the conclusion
          # where it states none, dated where the page dates it
          def events
            return [] unless closure

            [Unit::Event.new(
              type: closure_type, date: closure["date"], successors: successors,
              certainty: STATED,
              date_certainty: closure["date"] ? STATED : nil
            )]
          end

          def closure_type
            shared_of(:event_types, successors.empty? ? CLOSURE : TRANSFER)
          end

          # The units the page states the work of a closed group went to: a
          # destination names a unit, or the working groups of a TSG where the
          # page names them as a body of work and states no one of them
          def successors
            closure.fetch("successors", []).flat_map do |destination|
              acronyms_of(destination["unit"], destination["workingGroups"])
            end.map { |acronym| unit_ref_of(acronym) }
          end

          def acronyms_of(unit, working_groups)
            working_groups ? snapshot.working_groups_of(unit) : [unit]
          end

          def closure
            row["closure"]
          end

          def history
            snapshot.history_of(row)
          end

          def sources
            [snapshot.source_of(reading)] + history_sources
          end

          def history_sources
            history ? [snapshot.source_of_history(history)] : []
          end

          def unit_ref_of(acronym)
            Unit::UnitRef.new(ref: unit_id_of(acronym))
          end

          def unit_id_of(acronym)
            format(UNITS, acronym: URI::DEFAULT_PARSER.escape(acronym))
          end

          # The shared value a scheme gives a value of the site, and the value
          # itself where no scheme knows it, so the record carries what the
          # site stated and #diagnostics reports it
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end
        end
      end
    end
  end
end
