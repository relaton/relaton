# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the IETF datatracker's register of groups
      # (relaton/org-units-research ietf.md, relaton/relaton#672) into unit
      # records: areas, working groups, research groups, directorates, teams,
      # programs, the IAB and the IESG, each under the group the datatracker
      # states it is under. The register states the state of a group and its
      # type by reference into two vocabularies of the datatracker's own, so a
      # reading takes them beside it, and it dates a change of state only in the
      # events of the group, which it states per group, so a reading takes those
      # where the history is wanted.
      #
      # The datatracker keeps a concluded and a replaced group in its register
      # and dates no conclusion in the record, so the facts a pair of snapshots
      # infers are the ones a reading cannot: a group the register drops is
      # concluded, and a group whose state changed gains the event.
      #
      #   units = Relaton::Org::Parsers::Ietf.parse(groups, at: "2026-12-05",
      #                                             states: states,
      #                                             types: types,
      #                                             previous: register,
      #                                             events: [quic_events],
      #                                             roles: [quic_roles])
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Ietf.write(units, "register")
      class Ietf
        autoload :Snapshot, "relaton/org/parsers/ietf/snapshot"
        autoload :Record, "relaton/org/parsers/ietf/record"

        SCHEME = "ietf"

        # Where the datatracker is read, and the path it states a reference by
        BASE = "https://datatracker.ietf.org"

        # The register of groups, as a record names it and where it is
        # published. The datatracker states a thousand records at most in a
        # page, and names the next page in each
        FEED = "ietf-datatracker-group"
        FEED_URL =
          "#{BASE}/api/v1/group/group/?format=json&limit=1000".freeze

        # The two vocabularies the register states a state and a type by
        # reference into, which give those references the names a scheme holds
        STATES = "ietf-datatracker-group-state"
        STATES_URL =
          "#{BASE}/api/v1/name/groupstatename/?format=json&limit=100".freeze
        TYPES = "ietf-datatracker-group-type"
        TYPES_URL =
          "#{BASE}/api/v1/name/grouptypename/?format=json&limit=100".freeze

        # The events and the roles of one group, which the datatracker states
        # per group and filters by the number it gives the group
        EVENTS = "ietf-datatracker-group-event"
        EVENTS_URL =
          "#{BASE}/api/v1/group/groupevent/?format=json&group=%<id>s".freeze
        ROLES = "ietf-datatracker-group-role"
        ROLES_URL =
          "#{BASE}/api/v1/group/role/?format=json&group=%<id>s".freeze

        # The two schemes the identifier_schemes scheme gives a group
        ACRONYM = "acronym"
        DATATRACKER = "datatracker"

        STATED = "stated"
        INFERRED = "inferred"
        CHARTER = "charter"
        STATE_CHANGE = "state-change"
        CONCLUSION = "conclusion"
        CONCLUDED = "concluded"

        class << self
          # A reading takes five feeds where the ISO reader takes one: the
          # register, the two vocabularies, and the events and the roles of the
          # groups whose history and whose people it reads
          # rubocop:disable Metrics/ParameterLists

          #
          # The unit records of one reading of the register: those this snapshot
          # states, each with the history its previous record held, then those
          # it drops, concluded from the pair of snapshots
          #
          # @param content [String] the register, a page of it, or its records
          # @param at [String] when the feeds were fetched
          # @param states [String] the vocabulary a state is stated by
          # @param types [String] the vocabulary a type is stated by
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot
          # @param events [Array<String>] the events of the groups whose history
          #   is read, one content per query
          # @param roles [Array<String>] the roles of the groups whose people
          #   are read, one content per query
          # @return [Array<Relaton::Org::Unit>]
          def parse(content, at:, states:, types:, previous: [], events: [],
                    roles: [])
            snapshot = Snapshot.new(
              content,
              at: at,
              states: states,
              types: types,
              events: events,
              roles: roles,
            )
            parse_snapshot(snapshot, previous)
          end
          # rubocop:enable Metrics/ParameterLists

          #
          # Writes the records of a snapshot as the register's files: one YAML
          # file per unit, named by the acronym the datatracker gives it
          #
          # @param units [Array<Relaton::Org::Unit>]
          # @param dir [String] the directory, made where it is absent
          # @return [Array<String>] the paths written
          def write(units, dir)
            FileUtils.mkdir_p(dir)
            units.map do |unit|
              path = File.join(dir, "#{acronym_of(unit)}.yaml")
              File.write(path, unit.to_yaml)
              path
            end
          end

          private

          # The records a snapshot states and the ones it drops, each with the
          # provenance of the run
          def parse_snapshot(snapshot, previous)
            earlier = previous.to_h { |unit| [acronym_of(unit), unit] }
            units = stated_of(snapshot, earlier) + dropped_of(earlier, snapshot)
            Parsers::Provenance.stamp(units, at: snapshot.at, parser: name)
          end

          # The units this snapshot states, each carrying what the register
          # already held of it; a unit stated here leaves the previous records
          def stated_of(snapshot, earlier)
            snapshot.unit_rows.map do |row|
              unit = Record.new(row, snapshot: snapshot).unit
              carry(earlier.delete(row["acronym"]), unit, snapshot)
            end
          end

          # The units the register dropped: those of the previous records that
          # this snapshot did not state
          def dropped_of(earlier, snapshot)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # A unit the register already held: where the datatracker states the
          # changes of state of the group, the record states the history itself
          # and the previous record adds nothing; where it states the current
          # state alone, the record keeps the history the register held and
          # gains the assignment and the event of a state this snapshot states
          # differently
          def carry(earlier, unit, snapshot)
            return unit unless earlier
            return unit if history_stated?(unit)

            from = last_status_of(earlier)
            to = last_status_of(unit)
            unit.status = earlier.status + (from == to ? [] : unit.status)
            unit.events = earlier.events + events_added(from, to, earlier,
                                                        snapshot)
            unit
          end

          def last_status_of(unit)
            unit.status.last&.status
          end

          # Whether the record states the history of the unit itself: the
          # datatracker dates each assignment a change of state gives it, and a
          # record read from the current state alone dates none
          def history_stated?(unit)
            unit.status.any?(&:valid)
          end

          # The event of a state this snapshot states and the previous one
          # stated differently: the datatracker states a change of state as an
          # event of its own, so the event of one that a reading dates only by
          # the snapshot that states the state it reached is the shared change
          # of state
          def events_added(from, to, earlier, snapshot)
            return [] if from == to

            [Unit::Event.new(
              type: STATE_CHANGE, date: snapshot.at,
              decision: snapshots_of(earlier, snapshot), certainty: STATED,
              date_certainty: INFERRED
            )]
          end

          # A unit the register dropped: the record the register held, with the
          # status the pair of snapshots infers and the event that concludes it.
          # The datatracker dates no conclusion in a record, so the event is
          # dated by the snapshot that first missed the unit, and a record that
          # is already concluded is carried as it stands
          def conclude(earlier, snapshot)
            return earlier if last_status_of(earlier) == CONCLUDED

            Parsers::SnapshotRule.conclude(
              earlier, snapshot.at,
              assignment: concluded_assignment_of(snapshot),
              event: conclusion_of(earlier, snapshot),
              sources: [snapshot.source]
            )
          end

          # The status the pair of snapshots infers, dated by the later one
          def concluded_assignment_of(snapshot)
            Unit::StatusAssignment.new(
              status: CONCLUDED,
              valid: Unit::Validity.new(from: snapshot.at),
              source: snapshot.source,
              certainty: INFERRED,
            )
          end

          def conclusion_of(earlier, snapshot)
            Unit::Event.new(
              type: CONCLUSION, date: snapshot.at,
              decision: snapshots_of(earlier, snapshot), certainty: INFERRED,
              date_certainty: INFERRED
            )
          end

          # The pair of snapshots an inferred event is read from, stated as the
          # document the register read them in: an event holds no source of its
          # own
          def snapshots_of(earlier, snapshot)
            Unit::DocumentRef.new(
              ref: FEED_URL,
              identifier: "previous sha256:#{digest_of(earlier)}; " \
                          "current sha256:#{snapshot.sha256}",
            )
          end

          # The digest of the snapshot a previous record was last read from,
          # where the record states one
          def digest_of(unit)
            unit.sources.reverse.find { |source| source.feed == FEED }&.sha256
          end

          # The acronym the datatracker gives a unit, read from the record's own
          # identifier
          def acronym_of(unit)
            unit.identifiers
              .find { |identifier| identifier.scheme == ACRONYM }
              .notation
          end
        end
      end
    end
  end
end
