# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class W3c
        # One group of the register as a unit record. The API states the facts
        # of a group as they stand at the snapshot: whether it is closed, the
        # charter it works under and when it ends, the group it works under
        # where it holds one, and when it was created. It names no word for
        # either state of a group and dates no change of any fact, so the
        # record states the status the boolean the API states is, and dates
        # nothing the API dates not.
        class Record
          # The body every unit of the register is a unit of, by its site
          SDO = { ref: "https://www.w3.org", name: "W3C" }.freeze

          # The kind of a group whose record states no type: the API types a
          # task force in the path of its URI alone. The kind of a group the
          # path names no word for, one of the bodies the register holds
          # beside the groups, is the shortname the API gives it, as the kinds
          # scheme holds it
          SEGMENTS = { "tf" => "Task force" }.freeze

          # The API's field for each identifier of a unit, by the scheme the
          # identifier_schemes scheme gives it
          IDENTIFIERS = { "shortname" => SHORTNAME, "id" => ID }.freeze

          #
          # @param reading [Relaton::Org::Parsers::W3c::Snapshot::Reading] one
          #   response of the register
          # @param snapshot [Relaton::Org::Parsers::W3c::Snapshot] the reading
          #   the record was read from
          def initialize(reading, snapshot:)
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
              status: status, parents: parents, charter: charter,
              events: events, sources: [snapshot.source_of(reading)]
            )
          end

          private

          attr_reader :reading, :snapshot

          # The response the reading read
          def row
            reading.row
          end

          #
          # The register URI of the unit, from the path the API gives it
          #
          # @return [String]
          def id
            unit_ref_of(reading.href)
          end

          def kind
            concept = kind_term
            Unit::Kind.new(
              scheme: SCHEME,
              concept: concept,
              shared: shared_of(:kinds, concept),
              duration: Schemes.duration_of_term(SCHEME, concept),
            )
          end

          # The body's own word for the kind of unit: the type the API states,
          # the word the path of the URI states where it states none, and the
          # shortname where the path states no word either, as it does for the
          # bodies the register holds beside the groups
          def kind_term
            row["type"] || SEGMENTS[path_of(reading.href)[0]] ||
              row["shortname"]
          end

          def identifiers
            IDENTIFIERS.map do |field, scheme|
              Unit::Identifier.new(
                scheme: scheme,
                notation: row[field].to_s,
                canonical: identifier_scheme(scheme)["canonical"],
              )
            end
          end

          def identifier_scheme(name)
            Schemes.identifier_schemes(SCHEME)
              .find { |entry| entry["scheme"] == name }
          end

          # The API states one name of a group, in English
          def names
            [Unit::Name.new(language: "en", text: row["name"])]
          end

          # The API states whether a group is closed in a boolean and names no
          # word for either state, so the record states the shared status the
          # boolean is
          def status
            [Unit::StatusAssignment.new(
              status: row["is_closed"] ? CONCLUDED : ACTIVE,
              source: snapshot.source_of(reading),
              certainty: STATED,
            )]
          end

          # The group the API states the unit works under where it holds one,
          # and the body itself, held as an organization, where it states
          # none: the groups the register holds are flat under the body
          def parents
            return [parentage_of(up)] if up

            [Unit::Parentage.new(
              organization: Unit::Agent.new(ref: ORGANIZATION,
                                            abbreviation: "W3C"),
            )]
          end

          # The group the API states as the parent of the group
          def up
            row.dig("_links", "up", "href")
          end

          def parentage_of(href)
            Unit::Parentage.new(unit: Unit::UnitRef.new(ref: unit_ref_of(href)))
          end

          # The register URI of the group a URI of the API names
          def unit_ref_of(href)
            type, shortname = path_of(href)
            format(UNITS, type: type, shortname: shortname)
          end

          # The two segments of the path the API gives a group
          def path_of(href)
            href.delete_prefix("#{BASE}/groups/").split("/")
          end

          # The charter the group works under: the API names the charter in
          # force and states when it ends, and states neither where the group
          # holds none. The date the API states a group began is the date of
          # its first charter, and not the date of the one in force, so the
          # validity states the end alone
          def charter
            return nil unless charter_uri && row["end-date"]

            Unit::Charter.new(
              document: Unit::DocumentRef.new(ref: charter_uri),
              valid: Unit::Validity.new(to: row["end-date"]),
            )
          end

          def charter_uri
            row.dig("_links", "active-charter", "href")
          end

          def events
            [formation] + conclusions
          end

          # One event for the formation of the group, dated where the API
          # dates it, and where the API states no date of its creation, by the
          # date it states the group began
          def formation
            created = row["creation-date"] || row["start-date"]
            Unit::Event.new(
              type: FORMATION,
              date: created,
              certainty: STATED,
              date_certainty: created ? STATED : nil,
            )
          end

          # One event for the closure the API states, dated by the date it
          # states the group ended where it states one. The end-date of a
          # group that is not closed is the end of the charter it works
          # under, which the charter of the record states, and not a fact of
          # the group's life
          def conclusions
            return [] unless row["is_closed"]

            [Unit::Event.new(
              type: CONCLUSION,
              date: row["end-date"],
              certainty: STATED,
              date_certainty: row["end-date"] ? STATED : nil,
            )]
          end

          # The shared value a scheme gives a value of the API, and the value
          # of the API where no scheme knows it, so the record carries what
          # the API stated and #diagnostics reports it
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end
        end
      end
    end
  end
end
