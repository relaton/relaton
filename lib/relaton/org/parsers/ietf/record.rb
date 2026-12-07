# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class Ietf
        # One group of the register as a unit record. The datatracker states the
        # facts of a unit as they stand at the snapshot, and dates a change of
        # state only in the events of the group: where a reading read those, the
        # record carries one assignment per change with the date of it, and
        # where it read none, one assignment from the state the register states,
        # which the snapshot dates and the feed does not.
        class Record
          # The body every unit of the register is a unit of, by its site
          SDO = { ref: "https://www.ietf.org", name: "IETF" }.freeze

          # The register URIs the parser mints: one per unit from the acronym
          # the datatracker gives it, stable across snapshots, and one for the
          # body itself, which the register holds as an organization and not as
          # a unit
          UNITS = "https://relaton.org/units/ietf/%<acronym>s"
          ORGANIZATION = "https://relaton.org/orgs/ietf"

          # The group the datatracker holds the body itself as, which the record
          # of a unit under it states as its organization
          BODY = "ietf"

          # The datatracker's field for each identifier of a unit, by the scheme
          # the identifier_schemes scheme gives it
          IDENTIFIERS = { "acronym" => ACRONYM, "id" => DATATRACKER }.freeze

          # The shared roles a member holds rather than a post, as the
          # member_roles scheme states them: a national body in a register, a
          # delegate, a member and a liaison. Everything else the scheme holds
          # is a post, an officer's or a staff one
          MEMBER_ROLES = %w[p-member o-member observer delegate national-body
                            member liaison expert representative
                            voting-member].freeze

          # The body that approves the charter of a unit, by the datatracker's
          # own value for its kind: the IESG charts a working group and the IRSG
          # a research group (ietf.md section 2 and section 9). The datatracker
          # states who operated a change of state and not the body that decided
          # it, so no other event names one
          DECIDED_BY = { "wg" => %w[iesg IESG], "rg" => %w[irsg IRSG] }.freeze

          # The form of the canonical URI of a group, which a closing note
          # states the successor of a replaced unit by
          SUCCESSOR = %r{datatracker\.ietf\.org/[a-z]+/([\w-]+)/about/}i

          #
          # @param row [Hash] one group of the register
          # @param snapshot [Relaton::Org::Parsers::Ietf::Snapshot] the reading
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
              identifiers: identifiers, names: names, status: status,
              parents: parents, members: members, posts: posts,
              charter: charter, events: events,
              sources: snapshot.sources_of(row)
            )
          end

          private

          attr_reader :row, :snapshot

          #
          # The register URI of the unit, from the acronym the datatracker gives
          # it
          #
          # @return [String]
          def id
            format(UNITS, acronym: row["acronym"])
          end

          def kind
            concept = snapshot.kind_term_of(row)
            shared = shared_of(:kinds, concept)
            Unit::Kind.new(
              scheme: SCHEME, concept: concept, shared: shared,
              duration: Schemes.duration_of_term(SCHEME, concept)
            )
          end

          def identifiers
            IDENTIFIERS.map do |field, scheme|
              Unit::Identifier.new(
                scheme: scheme, notation: row[field].to_s,
                canonical: identifier_scheme(scheme)["canonical"]
              )
            end
          end

          def identifier_scheme(name)
            Schemes.identifier_schemes(SCHEME)
              .find { |entry| entry["scheme"] == name }
          end

          # The datatracker states one name of a group, in English
          def names
            [Unit::Name.new(language: "en", text: row["name"])]
          end

          # One assignment per change of state the datatracker dates, in the
          # order they happened, and where it dates none, one from the state the
          # register states
          def status
            return [assignment_of(row["state"])] if transitions.empty?

            transitions.map do |record|
              assignment_of(record["state"], record["time"])
            end
          end

          def assignment_of(state, from = nil)
            Unit::StatusAssignment.new(
              status: shared_of(:status, snapshot.state_name_of(state)),
              valid: from && Unit::Validity.new(from: from),
              source: snapshot.source,
              certainty: STATED,
            )
          end

          # The parent of the unit: the group the register states it is under,
          # named by its acronym where the reading held that group and by the
          # number the datatracker gives it where it did not, and the body
          # itself, held as an organization, where the register states no parent
          # or states the body's own record
          def parents
            reference = row["parent"]
            acronym = snapshot.parent_acronym_of(row)
            return [parentage_of_body] if reference.nil? || acronym == BODY
            return [parentage_of(acronym)] if acronym

            [parentage_of_number(snapshot.slug_of(reference))]
          end

          def parentage_of(acronym)
            Unit::Parentage.new(
              unit: Unit::UnitRef.new(ref: format(UNITS, acronym: acronym)),
            )
          end

          def parentage_of_number(number)
            Unit::Parentage.new(
              unit: Unit::UnitRef.new(scheme: DATATRACKER, notation: number),
            )
          end

          def parentage_of_body
            Unit::Parentage.new(
              organization: Unit::Agent.new(ref: ORGANIZATION,
                                            abbreviation: "IETF"),
            )
          end

          # The roles the datatracker states a person holds in the group, each
          # with the shared role the member_roles scheme maps its slug to
          def roles
            snapshot.roles_of(row).map do |record|
              [record,
               shared_of(:member_roles, snapshot.slug_of(record["name"]))]
            end
          end

          def posts
            roles.reject { |_record, role| MEMBER_ROLES.include?(role) }
              .map { |record, role| post_of(record, role) }
          end

          def members
            roles.select { |_record, role| MEMBER_ROLES.include?(role) }
              .map { |record, role| membership_of(record, role) }
          end

          def post_of(record, role)
            Unit::Post.new(role: role, holder: holder_of(record))
          end

          def membership_of(record, role)
            Unit::Membership.new(member: holder_of(record), role: role)
          end

          # A person the datatracker states by the reference it gives them, and
          # whose role it dates not at all
          def holder_of(record)
            Unit::Agent.new(ref: snapshot.url_of(record["person"]))
          end

          # The charter the group works under, with the date it was approved
          # where the events of the group state it: the datatracker holds that
          # date in no field of the record
          def charter
            return nil unless charter_document

            Unit::Charter.new(document: charter_document,
                              valid: charter_validity)
          end

          def charter_document
            return nil unless row["charter"]

            Unit::DocumentRef.new(
              ref: snapshot.url_of(row["charter"]),
              identifier: snapshot.slug_of(row["charter"]),
            )
          end

          def charter_validity
            approval = transitions.find { |record| charter_approval?(record) }
            return nil unless approval

            Unit::Validity.new(from: approval["time"])
          end

          # One event per event of the group that the shared vocabulary names,
          # in the order they happened
          def events
            lifecycle_events.map { |record| event_of(record) }
          end

          # The changes of state the datatracker dates and names the state it
          # set, in the order they happened
          def transitions
            lifecycle_events.select { |record| record["state"] }
          end

          # The events of the group that the event_types scheme holds a type
          # for, which the milestone and the notification it states are not
          def lifecycle_events
            @lifecycle_events ||= snapshot.events_of(row)
              .select { |record| event_type_of(record) }
              .sort_by { |record| record["time"] }
          end

          def event_of(record)
            approval = charter_approval?(record)
            Unit::Event.new(
              type: event_type_of(record), date: record["time"],
              actor: actor_of(record),
              decided_by: approval ? decided_by : nil,
              decision: approval ? charter_document : nil,
              successors: successors_of(record), certainty: STATED,
              date_certainty: record["time"] ? STATED : nil
            )
          end

          # The person the datatracker states made the change: it states them
          # by the reference it gives them, and states no name of them
          def actor_of(record)
            return nil unless record["by"]

            Unit::Agent.new(ref: snapshot.url_of(record["by"]))
          end

          # The shared type of an event: from the first clause of what it says
          # where the scheme holds that, as it holds the approval of a charter,
          # and else from the type the datatracker gives it, as it holds a
          # change of state and a closing note. An event it holds neither way
          # is not a lifecycle event
          def event_type_of(record)
            [clause_of(record["desc"]), record["type"]].filter_map do |term|
              resolved = Schemes.resolve(:event_types, SCHEME, term)
              resolved unless resolved.is_a?(Schemes::Diagnostic)
            end.first
          end

          # The first clause of what an event says: the text before its first
          # comma, with the whitespace around it removed and nothing else. It is
          # a term to look up and never a text to show, so where the datatracker
          # writes markup in a clause the lookup misses and the event is read
          # from the type the datatracker gives it
          def clause_of(desc)
            desc.to_s.split(",").first.to_s.strip
          end

          def charter_approval?(record)
            event_type_of(record) == CHARTER
          end

          # The body that approves the charter of a unit of this kind, where the
          # research file names one
          def decided_by
            acronym, abbreviation = DECIDED_BY.fetch(
              snapshot.kind_term_of(row), []
            )
            return nil unless acronym

            Unit::Agent.new(ref: format(UNITS, acronym: acronym),
                            abbreviation: abbreviation)
          end

          # The unit a closing note states the group was replaced by, where the
          # note states the canonical datatracker URI of its successor
          def successors_of(record)
            acronym = record["desc"].to_s[SUCCESSOR, 1]
            return [] unless acronym

            [Unit::UnitRef.new(ref: format(UNITS, acronym: acronym),
                               scheme: ACRONYM, notation: acronym)]
          end

          # The shared value a scheme gives a value of the datatracker, and the
          # value itself where no scheme knows it, so the record carries what
          # the datatracker stated and #diagnostics reports it
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end
        end
      end
    end
  end
end
