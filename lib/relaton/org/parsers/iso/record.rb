# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class Iso
        # One record of the feed as a unit record. The feed states the facts of
        # a unit as they stand at the snapshot and dates none of them but its
        # formation, so no fact here carries an interval: an interval with no
        # end is the record's way of saying a fact still holds.
        class Record
          # The body every unit of the feed is a unit of, by its site
          SDO = { ref: "https://www.iso.org", name: "ISO" }.freeze

          # The reference carries the kind of a unit in its grammar and the feed
          # has no type field: each word of that grammar, as the kinds scheme
          # holds the ISO term for it
          TERMS = {
            "TC" => "Technical committee",
            "SC" => "Subcommittee",
            "JTC" => "Joint technical committee",
            "JSC" => "Joint subcommittee",
            "PC" => "Project committee",
            "JSyC" => "Joint systems committee",
            "WG" => "Working group",
          }.freeze

          # The feed's field for each identifier of a unit, by the scheme the
          # identifier_schemes scheme gives it
          IDENTIFIERS = {
            "reference" => REFERENCE_SCHEME,
            "id" => ID_SCHEME,
          }.freeze

          # The feed's list of the members of each role, as the member_roles
          # scheme holds the ISO term for the role
          MEMBERS = %w[pMembers oMembers].freeze

          # The feed's list of each kind of liaison, with the register a target
          # of that kind is in, the field that names it and the scheme of that
          # name. The feed classes no liaison, so the kind of list is its type
          LIAISONS = {
            "committeeLiaisons" => {
              register: UNITS,
              field: "reference",
              scheme: REFERENCE_SCHEME,
            },
            "organizationLiaisons" => {
              register: ORGANIZATIONS,
              field: "acronym",
              scheme: nil,
            },
          }.freeze

          #
          # @param row [Hash] one record of the feed
          # @param snapshot [Relaton::Org::Parsers::Iso::Snapshot] the reading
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
              identifiers: identifiers, names: names,
              status: status, parents: parents,
              members: members, secretariats: secretariats, liaisons: liaisons,
              events: events, sources: [snapshot.source]
            )
          end

          private

          attr_reader :row, :snapshot

          #
          # The register URI of the unit, from the number ISO gives it
          #
          # @return [String]
          def id
            format(UNITS, id: row["id"])
          end

          def kind
            shared = shared_of(:kinds, concept)
            Unit::Kind.new(
              scheme: SCHEME,
              concept: concept,
              shared: shared,
              duration: Schemes.duration_of_term(SCHEME, concept),
            )
          end

          # The ISO term for the kind of a unit, which only its reference states
          def concept
            TERMS.fetch(term, term)
          end

          # The word of the reference that is a kind of unit: the one the terms
          # hold, else the first word that is not a body, so that a kind the
          # terms lack is reported on the record and not lost
          def term
            words.find { |word| TERMS.key?(word) } || (words - bodies).first
          end

          def words
            segments.last.split(/\s+/)
          end

          # The bodies the reference names a unit a committee of: the leading
          # word of each of its parts, less the words that are a kind of unit
          def bodies
            segments.map { |segment| segment.split(/\s+/).first }
              .reject { |word| TERMS.key?(word) }
              .uniq
          end

          def segments
            row["reference"].split("/")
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

          def names
            row["title"].filter_map do |language, text|
              Unit::Name.new(language: language, text: text) if text
            end
          end

          def status
            [Unit::StatusAssignment.new(
              status: shared_of(:status, row["status"]),
              source: snapshot.source,
              certainty: STATED,
            )]
          end

          # The unit this one is a subcommittee of, and where the feed states
          # none, the bodies a joint committee is a committee of: a unit of one
          # body is a root, and a body is an organization and not a unit
          def parents
            return [parentage_of(row["parentId"])] if row["parentId"]
            return [] if bodies.one?

            bodies.map { |body| parentage_of_body(body) }
          end

          def parentage_of(number)
            Unit::Parentage.new(
              unit: Unit::UnitRef.new(ref: format(UNITS, id: number)),
            )
          end

          def parentage_of_body(body)
            Unit::Parentage.new(
              organization: Unit::Agent.new(
                ref: format(BODIES, body: body.downcase),
                abbreviation: body,
              ),
            )
          end

          def members
            MEMBERS.flat_map do |field|
              entries_of(row[field]).map do |entry|
                Unit::Membership.new(
                  member: organization_of(entry),
                  role: shared_of(:member_roles, field),
                )
              end
            end
          end

          def secretariats
            return [] unless row["secretariat"]

            holder = organization_of(row["secretariat"])
            [Unit::Secretariat.new(organization: holder)]
          end

          # A national body or an organization a unit holds a liaison to: the
          # number ISO gives it and the short form the feed prints beside it
          def organization_of(entry)
            Unit::Agent.new(
              ref: format(ORGANIZATIONS, id: entry["id"]),
              abbreviation: entry["acronym"],
            )
          end

          def liaisons
            LIAISONS.flat_map do |field, shape|
              entries_of(row[field]).map do |entry|
                Unit::Liaison.new(
                  target: target_of(entry, shape),
                  type: shared_of(:liaison_types, field),
                )
              end
            end
          end

          # The feed states the reference of a committee liaison where it holds
          # one, and the short form of an organization liaison
          def target_of(entry, shape)
            Unit::UnitRef.new(
              ref: format(shape[:register], id: entry["id"]),
              scheme: shape[:scheme],
              notation: entry[shape[:field]],
            )
          end

          def events
            [Unit::Event.new(
              type: shared_of(:event_types, FORMATION),
              date: row["creationDate"],
              certainty: STATED,
              date_certainty: row["creationDate"] ? STATED : nil,
            )]
          end

          # The shared value a scheme gives a value of the feed, and the value
          # of the feed where no scheme knows it, so the record carries what the
          # feed stated and #diagnostics reports it
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end

          # The feed writes both null and an empty list for a list that is empty
          def entries_of(value)
            value || []
          end
        end
      end
    end
  end
end
