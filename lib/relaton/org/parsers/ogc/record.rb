# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class Ogc
        # One page of the site as a unit record. The register states the facts
        # of a unit as they stand at the snapshot and dates none of them but the
        # publication and the modification of the page, which are the site's own
        # dates and not the body's: no fact here carries an interval, and the
        # one assignment of a status is dated by the reading where the record
        # dates it not.
        #
        # The states, the votes and the rosters are stated in the documents the
        # Technical Committee issues, which the site publishes as no register,
        # so a record carries one only where a reading holds it. A reading sets
        # what it holds on the record, in the body's own words, under one key:
        #
        #   "ogc": {
        #     "kind": "Technical Committee",
        #     "state": "inactive",
        #     "date": "2025-06-20",
        #     "events": [{ "type": "disband", "date": "2025-09-24",
        #                  "ref": "https://www.ogc.org/…", "decision": "…" }],
        #     "members": [{ "name": "…", "role": "Observer",
        #                   "period": "2025-2026", "from": "2025-09-24" }]
        #   }
        #
        # A member who missed two consecutive votes is recorded as the
        # procedures state that, by a reading that holds the role the member
        # took and the date of it: the record infers no role, because the site
        # states the rule and never the member it was applied to.
        class Record
          # The body every unit of the register is a unit of, by its site
          SDO = { ref: "https://www.ogc.org",
                  name: "Open Geospatial Consortium" }.freeze

          # The organizations a record names and the register holds no record
          # of: the body itself, and the two committees the procedures give a
          # decision to
          BODY = { ref: ORGANIZATION, name: "Open Geospatial Consortium",
                   abbreviation: "OGC" }.freeze
          TECHNICAL_COMMITTEE = {
            ref: format(COMMITTEE, committee: "tc"),
            name: "Technical Committee", abbreviation: "TC"
          }.freeze
          PLANNING_COMMITTEE = {
            ref: format(COMMITTEE, committee: "pc"),
            name: "Planning Committee", abbreviation: "PC"
          }.freeze

          # The organization a unit of a shared kind is a unit of, by the
          # structure the research file states (ogc.md section 3): a working
          # group supports the work of the Technical Committee, and every other
          # kind is a unit of the body itself
          PARENT_OF = {
            "standards-working-group" => TECHNICAL_COMMITTEE,
            "domain-working-group" => TECHNICAL_COMMITTEE,
          }.freeze

          # The body that decides an event of a unit, by the shared type of the
          # event: the Planning Committee approves the formation of a subgroup
          # and its charter on the recommendation of the Technical Committee,
          # which votes on every other change of a subgroup (ogc.md section 4)
          DECIDED_BY = {
            "formation" => PLANNING_COMMITTEE,
            "charter" => PLANNING_COMMITTEE,
          }.freeze

          # The key a reading sets what it holds of a unit beyond the register
          STATEMENT = "ogc"

          # The abbreviation the site prints beside a Standards Working Group,
          # in parentheses at the end of the title it gives it
          ABBREVIATION_IN_TITLE = /\(([^()]+)\)\z/

          #
          # @param row [Hash] one page of the site
          # @param snapshot [Relaton::Org::Parsers::Ogc::Snapshot] the reading
          #   the record was read from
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
              identifiers: identifiers, names: names, scope: scope,
              status: status, parents: parents, members: members,
              events: events, sources: snapshot.sources_of(row)
            )
          end

          private

          attr_reader :row, :snapshot

          #
          # The register URI of the unit, from the slug the site gives its page
          #
          # @return [String]
          def id
            format(UNITS, slug: row["slug"])
          end

          def kind
            concept = stated["kind"] || REGISTERS.fetch(row["type"])[:kind]
            shared = shared_of(:kinds, concept)
            Unit::Kind.new(
              scheme: SCHEME, concept: concept, shared: shared,
              duration: Schemes.duration_of_term(SCHEME, concept)
            )
          end

          # The slug the site gives the page, which is the canonical identifier,
          # the abbreviation its title states, and the number the site gives the
          # page, in the order the research file lists them
          def identifiers
            [identifier_of(SLUG, row["slug"]),
             abbreviation && identifier_of(ABBREVIATION, abbreviation),
             identifier_of(REST_ID, row["id"])].compact
          end

          def identifier_of(scheme, notation)
            Unit::Identifier.new(
              scheme: scheme, notation: notation.to_s,
              canonical: identifier_scheme(scheme)["canonical"]
            )
          end

          def identifier_scheme(name)
            Schemes.identifier_schemes(SCHEME)
              .find { |entry| entry["scheme"] == name }
          end

          # The abbreviation in the title of a page, where the title states one:
          # a Standards Working Group is named with it, and a Domain Working
          # Group is not
          def abbreviation
            row["title"]["rendered"][ABBREVIATION_IN_TITLE, 1]
          end

          # The site states one name of a unit, in English, as its title states
          # it, abbreviation included
          def names
            [Unit::Name.new(language: "en", text: row["title"]["rendered"])]
          end

          # The terms of the area of a unit, each a scope in English: the site
          # states what a group works on as the terms of its area and as no
          # prose a record may read, because the description of a group is
          # published as markup
          def scope
            snapshot.area_names_of(row).map do |text|
              Unit::Scope.new(language: "en", text: text)
            end
          end

          # One assignment of a status: the state a reading holds where it holds
          # one, and else the state the procedures give a subgroup that has not
          # elected otherwise, which the register does not state and the record
          # therefore infers. The register dates no state, so the assignment is
          # dated by the reading where the record dates it not
          def status
            [Unit::StatusAssignment.new(
              status: shared_of(:status, state),
              valid: Unit::Validity.new(from: stated["date"] || snapshot.at),
              source: snapshot.reading_of(row).register.source,
              certainty: certainty_of_state,
            )]
          end

          def state
            stated["state"] || PERSISTENT
          end

          def certainty_of_state
            stated["state"] ? STATED : INFERRED
          end

          def parents
            [Unit::Parentage.new(organization: Unit::Agent.new(**parent))]
          end

          def parent
            PARENT_OF.fetch(kind.shared, BODY)
          end

          # The events a reading holds, each with the body the procedures give
          # the decision to, and the document it states the decision by
          def events
            entries_of(stated["events"]).map do |entry|
              type = shared_of(:event_types, entry["type"])
              Unit::Event.new(
                type: type, date: entry["date"], decided_by: decided_by(type),
                decision: document_of(entry), certainty: STATED,
                date_certainty: entry["date"] ? STATED : nil
              )
            end
          end

          # The body the procedures give an event of this shared type to
          def decided_by(type)
            Unit::Agent.new(**DECIDED_BY.fetch(type, TECHNICAL_COMMITTEE))
          end

          def document_of(entry)
            return nil unless entry["ref"] || entry["decision"]

            Unit::DocumentRef.new(ref: entry["ref"],
                                  identifier: entry["decision"])
          end

          # The roster a reading holds, one membership per role a member took,
          # over the interval the reading dates it: a member who took another
          # role is another membership, and the record states the change where
          # the reading states it and never from the rule the procedures give
          def members
            entries_of(stated["members"]).map do |entry|
              Unit::Membership.new(
                member: Unit::Agent.new(ref: entry["ref"], name: entry["name"]),
                role: shared_of(:member_roles, entry["role"]),
                period: entry["period"], valid: validity_of(entry)
              )
            end
          end

          def validity_of(entry)
            return nil unless entry["from"] || entry["to"]

            Unit::Validity.new(from: entry["from"], to: entry["to"])
          end

          # What a reading holds of a unit beyond the register, in the body's
          # own words, and nothing where it holds none
          def stated
            row[STATEMENT] || {}
          end

          # The shared value a scheme gives a value of the site, and the value
          # itself where no scheme knows it, so the record carries what the site
          # stated and #diagnostics reports it
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end

          # A reading states a list not at all where it holds none
          def entries_of(value)
            value || []
          end
        end
      end
    end
  end
end
