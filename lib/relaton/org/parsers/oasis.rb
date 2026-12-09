# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the committees, open projects and technical advisory groups the
      # OASIS site publishes through its WordPress REST API into unit records:
      # one record per post of the project-committee type, read with the two
      # vocabularies its records state a status and a kind by. A record states
      # its full name, the acronym and the community page its meta holds, the
      # number the site gives it, its status (active or completed) and its kind
      # as the taxonomies name them, and the day it closed where the prose of
      # its content states one. It states no chair, no roster and no
      # secretariat, and the record carries none.
      #
      # A unit the register drops is concluded from the pair of snapshots, and
      # a unit whose status changed between them gains the event, because the
      # register dates no status:
      #
      #   units = Relaton::Org::Parsers::Oasis.parse(
      #     register, at: "2026-12-09", statuses: statuses, types: types,
      #     previous: register_of_an_earlier_reading
      #   )
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Oasis.write(units, "register")
      class Oasis
        autoload :Snapshot, "relaton/org/parsers/oasis/snapshot"
        autoload :Record, "relaton/org/parsers/oasis/record"

        SCHEME = "oasis"

        # Where the register and the two vocabularies its records state a
        # status and a kind by are read
        BASE = "https://www.oasis-open.org"

        # The register as a record names it, and where it is published
        FEED = "oasis-rest-committee"
        FEED_URL = "#{BASE}/wp-json/wp/v2/project-committee".freeze

        # The vocabulary a record states its status by, and where it is
        # published
        STATUSES = "oasis-rest-committee-status"
        STATUSES_URL = "#{BASE}/wp-json/wp/v2/committee-status".freeze

        # The vocabulary a record states its kind by, and where it is
        # published
        TYPES = "oasis-rest-project-type"
        TYPES_URL = "#{BASE}/wp-json/wp/v2/project-type".freeze

        # The register URIs the parser mints: one per unit from the number the
        # site gives it, stable across snapshots; one for the body itself,
        # which the register holds as the organization every unit is a unit of
        UNITS = "https://relaton.org/units/oasis/%<id>s"
        ORGANIZATION = "https://relaton.org/orgs/oasis"

        # The identifier schemes the identifier_schemes scheme gives a unit of
        # this body, and the field of a record that states each
        ID_SCHEME = "oasis-rest-id"
        ACRONYM_SCHEME = "oasis-acronym"
        URL_SCHEME = "oasis-url"

        STATED = "stated"
        INFERRED = "inferred"
        STATE_CHANGE = "state-change"
        CONCLUSION = "conclusion"
        CONCLUDED = "concluded"

        # The event a change of status between two snapshots is, where the
        # shared vocabulary names the change
        TRANSITIONS = {
          "active" => { "concluded" => "conclusion" },
        }.freeze

        class << self
          #
          # The unit records of one reading of the register: those this
          # snapshot states, each with the history its previous record held,
          # then those it drops, concluded from the pair of snapshots
          #
          # @param content [String] the register
          # @param at [String] when the register was fetched
          # @param statuses [String] the vocabulary a record states its status
          #   by
          # @param types [String] the vocabulary a record states its kind by
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot
          # @return [Array<Relaton::Org::Unit>]
          def parse(content, at:, statuses:, types:, previous: [])
            snapshot = Snapshot.new(content, at: at, statuses: statuses,
                                             types: types)
            earlier = previous.to_h { |unit| [number_of(unit), unit] }
            units = stated_of(snapshot, earlier) + dropped_of(earlier, snapshot)
            Parsers::Provenance.stamp(units, at: at, parser: name)
          end

          #
          # Writes the records of a snapshot as the register's files: one YAML
          # file per unit, named by the number the site gives it
          #
          # @param units [Array<Relaton::Org::Unit>]
          # @param dir [String] the directory, made where it is absent
          # @return [Array<String>] the paths written
          def write(units, dir)
            FileUtils.mkdir_p(dir)
            units.map do |unit|
              path = File.join(dir, "#{number_of(unit)}.yaml")
              File.write(path, unit.to_yaml)
              path
            end
          end

          private

          # The units this snapshot states, each carrying what the register
          # already held of it; a unit stated here leaves the previous records
          def stated_of(snapshot, earlier)
            snapshot.rows.values.map do |row|
              unit = Record.new(row, snapshot: snapshot).unit
              carry(earlier.delete(row["id"].to_s), unit, snapshot)
            end
          end

          # The units the register dropped: those of the previous records that
          # this snapshot did not state
          def dropped_of(earlier, snapshot)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # A unit the register already held: its record keeps the statuses the
          # register held, adds the events this reading states that the
          # register did not, and gains the assignment and the event of a
          # status this reading states differently
          def carry(earlier, unit, snapshot)
            return unit unless earlier

            from = last_status_of(earlier)
            to = last_status_of(unit)
            unit.status = earlier.status + (from == to ? [] : unit.status)
            unit.events = earlier.events + events_added(earlier, unit,
                                                        snapshot, from, to)
            unit
          end

          def last_status_of(unit)
            unit.status.last&.status
          end

          # The events a reading adds to a unit the register held: those it
          # states that the register did not, and the event of the change of a
          # status where the register states the change not itself
          def events_added(earlier, unit, snapshot, from, to)
            stated = newly_stated_of(earlier, unit)
            type = transition_type_of(from, to, unit)
            return stated unless type

            stated + [transition_of(type, earlier, snapshot)]
          end

          # The events a reading states that the register did not hold: an
          # event is held already where the register holds one of its type and
          # date
          def newly_stated_of(earlier, unit)
            unit.events.reject do |event|
              earlier.events.any? do |held|
                held.type == event.type && held.date == event.date
              end
            end
          end

          # The shared type of the event a change of status between two
          # snapshots is, and nil where the status did not change or the
          # reading states the change itself
          def transition_type_of(from, to, unit)
            return nil if from == to

            type = TRANSITIONS.dig(from, to) || STATE_CHANGE
            type unless unit.events.any? { |event| event.type == type }
          end

          # The event of a change of status the register dates not: it is dated
          # by the snapshot that states the new status, with the certainty that
          # dating has
          def transition_of(type, earlier, snapshot)
            Unit::Event.new(
              type: type, date: snapshot.at,
              decision: snapshots_of(earlier, snapshot), certainty: STATED,
              date_certainty: INFERRED
            )
          end

          # A unit the register dropped: the record the register held, with the
          # statuses closed at the snapshot date and the status the pair of
          # snapshots infers, the event that concludes it, and the sources the
          # snapshot read. A record that is already concluded is carried as it
          # stands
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
              decision: snapshots_of(earlier, snapshot),
              certainty: INFERRED, date_certainty: INFERRED
            )
          end

          # The pair of snapshots an event is read from, stated as the document
          # the register read them in: an event holds no source of its own,
          # except the one a record states
          def snapshots_of(earlier, snapshot)
            Unit::DocumentRef.new(
              ref: snapshot.page,
              identifier: "previous sha256:#{digest_of(earlier)}; " \
                          "current sha256:#{snapshot.sha256}",
            )
          end

          # The digest of the snapshot a previous record was last read from,
          # where the record states one
          def digest_of(unit)
            unit.sources.reverse.find { |source| source.feed == FEED }&.sha256
          end

          # The number the site gives a unit, read from the record's own
          # identifier
          def number_of(unit)
            unit.identifiers
              .find { |identifier| identifier.scheme == ID_SCHEME }
              .notation
          end
        end
      end
    end
  end
end
