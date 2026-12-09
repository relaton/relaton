# frozen_string_literal: true

require "cgi"
require "date"

module Relaton
  module Org
    module Parsers
      class Oasis
        # One post of the register as a unit record. The register states the
        # facts of a unit as they stand at the snapshot and dates none of them
        # but the closure its content may state in prose, so no fact here
        # carries an interval: the status the record states is dated by no
        # reading, and the one event it may state is dated by the body itself.
        #
        # The register states no chair, no roster and no secretariat, and the
        # record carries none. It states no formation, no rename and no
        # charter: the dates a charter may state are not the register's to
        # state.
        class Record
          # The body every unit of the register is a unit of, by its site
          SDO = { ref: BASE, name: "OASIS Open",
                  abbreviation: "OASIS" }.freeze

          # The body itself as the organization over every unit: the register
          # holds no record of it
          ORGANIZATION_AGENT = { ref: ORGANIZATION, name: "OASIS Open",
                                 abbreviation: "OASIS" }.freeze

          ENGLISH = "en"

          # The prose with which the content of a record states the day its
          # unit closed: the closure, the body that decided it where the
          # record names one, and the day the body states it on
          CLOSURE = /\bclosed(?:\s+by\s+(?<decider>[^,.]{2,80}?))?\s+on
              \s+(?<day>\d{1,2})\s+(?<month>[A-Z][a-z]+)\s+(?<year>\d{4})/x

          #
          # @param row [Hash] one record of the register
          # @param snapshot [Relaton::Org::Parsers::Oasis::Snapshot] the
          #   reading the record was read from
          def initialize(row, snapshot:)
            @row = row
            @snapshot = snapshot
          end

          #
          # The record as a unit record
          #
          # @return [Relaton::Org::Unit]
          def unit
            Unit.new(
              id: id, sdo: Unit::Agent.new(**SDO), kind: kind,
              identifiers: identifiers, names: names, status: status,
              parents: parents, events: events,
              sources: snapshot.sources_of(row)
            )
          end

          private

          attr_reader :row, :snapshot

          #
          # The register URI of the unit, from the number the site gives it
          #
          # @return [String]
          def id
            format(UNITS, id: row["id"])
          end

          # The kind of the unit, as the kind vocabulary names the term the
          # record states it by. The register states a kind for some units
          # only: a unit of no stated kind states no kind, and the record
          # carries none
          def kind
            concept = snapshot.type_name_of(row)
            return nil unless concept

            Unit::Kind.new(
              scheme: SCHEME, concept: concept,
              shared: shared_of(:kinds, concept),
              duration: Schemes.duration_of_term(SCHEME, concept),
              source: snapshot.type_source
            )
          end

          # The number the site gives the unit, which is the canonical
          # identifier, the acronym its meta states, and the page its
          # community lives at, in that order
          def identifiers
            [identifier_of(ID_SCHEME, row["id"]),
             stated_identifier_of(ACRONYM_SCHEME, acronym),
             stated_identifier_of(URL_SCHEME, page)].compact
          end

          def identifier_of(scheme, notation)
            Unit::Identifier.new(
              scheme: scheme, notation: notation.to_s,
              canonical: identifier_scheme(scheme)["canonical"]
            )
          end

          # The identifier a field of the meta states, where it states one:
          # the register writes an empty string where it states none
          def stated_identifier_of(scheme, value)
            identifier_of(scheme, value) if value && !value.strip.empty?
          end

          def acronym
            row.dig("meta", "acronym")
          end

          def page
            row.dig("meta", "external_url")
          end

          def identifier_scheme(name)
            Schemes.identifier_schemes(SCHEME)
              .find { |entry| entry["scheme"] == name }
          end

          # The site states one name of a unit, in English, as its title
          def names
            [Unit::Name.new(language: ENGLISH,
                            text: row["title"]["rendered"])]
          end

          # One assignment of a status: the term the status vocabulary gives
          # the one the record states, which the register dates not. The
          # register writes no term where it states none
          def status
            name = snapshot.status_name_of(row)
            return [] unless name

            [Unit::StatusAssignment.new(
              status: shared_of(:status, name),
              source: snapshot.status_source,
              certainty: STATED,
            )]
          end

          # The body itself, which the register holds as the organization
          # every unit of it is a unit of, and holds no record of
          def parents
            [Unit::Parentage.new(
              organization: Unit::Agent.new(**ORGANIZATION_AGENT),
            )]
          end

          # The closures the content of a record states, each with the day the
          # body states it on, and the body that decided it where the record
          # names one
          def events
            prose.to_enum(:scan, CLOSURE).map { event_of(Regexp.last_match) }
          end

          def event_of(match)
            date = date_of(match)
            Unit::Event.new(
              type: shared_of(:event_types, "closure"), date: date,
              decided_by: decider_of(match), certainty: STATED,
              date_certainty: date ? STATED : nil, source: snapshot.source
            )
          end

          # The day a closure states, as the record model writes a date: a
          # day the prose states in a form the model holds none of is not
          # stated
          def date_of(match)
            Date.strptime("#{match[:day]} #{match[:month]} #{match[:year]}",
                          "%d %B %Y").iso8601
          rescue Date::Error
            nil
          end

          def decider_of(match)
            return nil unless match[:decider]

            Unit::Agent.new(name: match[:decider].strip)
          end

          # The content of a record as prose: the markup the site renders it
          # in is dropped, and the entities it writes are read as the
          # characters they name
          def prose
            CGI.unescapeHTML(row["content"]["rendered"].gsub(/<[^>]+>/, " "))
          end

          # The shared value a scheme gives a value of the register, and the
          # value of the register where no scheme knows it, so the record
          # carries what the register stated and #diagnostics reports it
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end
        end
      end
    end
  end
end
