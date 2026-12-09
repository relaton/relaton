# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the W3C API's register of groups into unit records: the working
      # groups, the interest groups, the community groups, the business groups
      # and the task forces under them, and the Advisory Board, the Advisory
      # Committee, the Board of Directors and the Technical Architecture Group
      # the register holds beside them. The register states one page of
      # references, each naming the group it references, and one response per
      # group, so a reading takes both: the pages for the groups the register
      # holds and the responses for the facts of each.
      #
      # Every row of the register is a unit of the body, flat under it and
      # under the group the API states a parent of where it states one. A group
      # states whether it is closed, the charter it works under and when it
      # ends, and when it was created, and states no change of any of them in
      # the record, so the record dates nothing the API dates not.
      #
      #   units = Relaton::Org::Parsers::W3c.parse(pages, groups,
      #                                           at: "2026-12-09")
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::W3c.write(units, "register")
      class W3c
        autoload :Snapshot, "relaton/org/parsers/w3c/snapshot"
        autoload :Record, "relaton/org/parsers/w3c/record"

        SCHEME = "w3c"

        # Where the API is read, and the first page of the register, which
        # names the next page in each response
        BASE = "https://api.w3.org"
        INDEX_URL = "#{BASE}/groups?page=1&items=100".freeze

        # The register as a record names it
        FEED = "w3c-api-groups"

        # The register URIs the parser mints: one per unit, from the path the
        # API gives it — the type and the shortname joined by a hyphen, so the
        # key holds one path segment and the shortnames the types share stay
        # distinct; stable across snapshots. One for the body itself, which
        # every group without a stated parent is a unit of
        UNITS = "https://relaton.org/units/w3c/%<type>s-%<shortname>s"
        ORGANIZATION = "https://relaton.org/orgs/w3c"

        # The two schemes the identifier_schemes scheme gives a group
        SHORTNAME = "w3c-shortname"
        ID = "w3c-id"

        STATED = "stated"
        INFERRED = "inferred"
        ACTIVE = "active"
        CONCLUDED = "concluded"
        FORMATION = "formation"
        CONCLUSION = "conclusion"
        STATE_CHANGE = "state-change"

        class << self
          #
          # The unit records of one reading of the register: those this
          # snapshot states, each with the history its previous record held,
          # then those it drops, concluded from the pair of snapshots
          #
          # @param pages [Array<String>] the pages of the register, in order
          # @param groups [Array<String>] the response of each group the
          #   register names
          # @param at [String] when the pages and the responses were fetched
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot
          # @return [Array<Relaton::Org::Unit>]
          def parse(pages, groups, at:, previous: [])
            snapshot = Snapshot.new(pages, groups, at: at)
            earlier = previous.to_h { |unit| [path_of(unit), unit] }
            stated = stated_of(snapshot, earlier)
            units = stated + dropped_of(snapshot, earlier)
            Parsers::Provenance.stamp(units, at: snapshot.at, parser: name)
          end

          #
          # Writes the records of a snapshot as the register's files: one YAML
          # file per unit, named by the path the API gives it
          #
          # @param units [Array<Relaton::Org::Unit>]
          # @param dir [String] the directory, made where it is absent
          # @return [Array<String>] the paths written
          def write(units, dir)
            FileUtils.mkdir_p(dir)
            units.map do |unit|
              path = File.join(dir, "#{stem_of(unit)}.yaml")
              File.write(path, unit.to_yaml)
              path
            end
          end

          private

          # The units this snapshot states, each carrying what the register
          # already held of it
          def stated_of(snapshot, earlier)
            snapshot.ordered_readings.map do |reading|
              unit = Record.new(reading, snapshot: snapshot).unit
              carry(earlier.delete(path_of(unit)), unit, snapshot)
            end
          end

          # The units the register dropped: those of the previous records that
          # this snapshot did not state
          def dropped_of(snapshot, earlier)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # A unit the register already held: the record keeps the history the
          # register held, for the API states no change of status in the record
          # of a group, and gains the assignment and the event of a status this
          # snapshot states differently
          def carry(earlier, unit, snapshot)
            return unit unless earlier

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

          # The event of a status this snapshot states and the previous one
          # stated differently, dated by the snapshot that states it
          def events_added(from, to, earlier, snapshot)
            return [] if from == to

            [Unit::Event.new(
              type: STATE_CHANGE,
              date: snapshot.at,
              decision: snapshots_of(earlier, snapshot),
              certainty: STATED,
              date_certainty: INFERRED,
            )]
          end

          # A unit the register dropped: the record the register held, with
          # the status the pair of snapshots infers and the event that
          # concludes it. A record that is already concluded is carried as it
          # stands
          def conclude(earlier, snapshot)
            return earlier if last_status_of(earlier) == CONCLUDED

            Parsers::SnapshotRule.conclude(
              earlier, snapshot.at,
              assignment: concluded_assignment_of(snapshot),
              event: conclusion_of(earlier, snapshot),
              sources: [snapshot.index_source]
            )
          end

          # The status the pair of snapshots infers, dated by the later one
          def concluded_assignment_of(snapshot)
            Unit::StatusAssignment.new(
              status: CONCLUDED,
              valid: Unit::Validity.new(from: snapshot.at),
              source: snapshot.index_source,
              certainty: INFERRED,
            )
          end

          def conclusion_of(earlier, snapshot)
            Unit::Event.new(
              type: CONCLUSION,
              date: snapshot.at,
              decision: snapshots_of(earlier, snapshot),
              certainty: INFERRED,
              date_certainty: INFERRED,
            )
          end

          # The pair of snapshots an inferred fact is read from, stated as the
          # document the register read them in: the digest of the response the
          # previous snapshot held the group by, and the digest of the pages
          # the later one read the register by
          def snapshots_of(earlier, snapshot)
            Unit::DocumentRef.new(
              ref: INDEX_URL,
              identifier: "previous sha256:#{digest_of(earlier)}; " \
                          "current sha256:#{snapshot.index_sha256}",
            )
          end

          # The digest of the response a previous record was read from, where
          # the record states one
          def digest_of(unit)
            unit.sources.reverse.find { |source| source.feed == FEED }&.sha256
          end

          # The path the API gives a unit, read from the record's own URI
          def path_of(unit)
            unit.id[%r{/units/w3c/(.+)\z}, 1]
          end

          # The name of the file a record is written to, from the path the API
          # gives it
          def stem_of(unit)
            path_of(unit).tr("/", "-")
          end
        end
      end
    end
  end
end
