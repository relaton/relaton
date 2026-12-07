# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the ISO Open Data feed of technical committees
      # (relaton/org-units-research iso.md, relaton/relaton#671) into unit
      # records: one JSON object per line, a unit each. The feed states a unit's
      # reference, its status, its names in English and French, its secretariat,
      # its members, its liaisons, the unit it is a subcommittee of and the date
      # it was formed. It states no working group, no dissolution, no date of a
      # change of status and no validity for a member or a secretariat, and the
      # record says so by dating nothing the feed dates not.
      #
      # A unit the feed drops is concluded from the pair of snapshots, and a
      # unit whose status changed between them gains the event, because the feed
      # states neither:
      #
      #   units = Relaton::Org::Parsers::Iso.parse(File.read("feed.jsonl"),
      #                                            at: "2026-12-05",
      #                                            previous: register)
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Iso.write(units, "register")
      class Iso
        autoload :Snapshot, "relaton/org/parsers/iso/snapshot"
        autoload :Record, "relaton/org/parsers/iso/record"

        SCHEME = "iso"

        # The feed as a record names it, and where it is published
        FEED = "iso-open-data"
        FEED_URL = "https://isopublicstorageprod.blob.core.windows.net" \
                   "/opendata/_latest/iso_technical_committees/json/" \
                   "iso_technical_committees.jsonl"

        REFERENCE_SCHEME = "iso-reference"
        ID_SCHEME = "iso-id"

        # The register URIs the parser mints: one per unit from the number ISO
        # gives it, stable across snapshots; one per body, whose organization a
        # joint committee is a committee of; one per organization ISO numbers,
        # which ISO publishes no URI for
        UNITS = "https://relaton.org/units/iso/%<id>s"
        BODIES = "https://relaton.org/orgs/%<body>s"
        ORGANIZATIONS = "https://relaton.org/orgs/iso/%<id>s"

        STATED = "stated"
        INFERRED = "inferred"
        FORMATION = "formation"
        STATE_CHANGE = "state-change"
        CONCLUSION = "conclusion"
        CONCLUDED = "concluded"

        # The event a change of status between two snapshots is, where the
        # shared vocabulary names the change
        TRANSITIONS = {
          "active" => { "suspended" => "suspension" },
          "suspended" => { "active" => "resumption" },
        }.freeze

        class << self
          #
          # The unit records of one reading of the feed: those this snapshot
          # states, each with the history its previous record held, then those
          # it drops, concluded from the pair of snapshots
          #
          # @param content [String] the feed, one JSON object per line
          # @param at [String] when the feed was fetched
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot
          # @return [Array<Relaton::Org::Unit>]
          def parse(content, at:, previous: [])
            snapshot = Snapshot.new(content, at: at)
            earlier = previous.to_h { |unit| [number_of(unit), unit] }
            units = stated_of(snapshot, earlier) + dropped_of(earlier, snapshot)
            Parsers::Provenance.stamp(units, at: at, parser: name)
          end

          #
          # Writes the records of a snapshot as the register's files: one YAML
          # file per unit, named by the number ISO gives it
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

          # The units the feed dropped: those of the previous records that this
          # snapshot did not state
          def dropped_of(earlier, snapshot)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # A unit the register already held: its record keeps the events and
          # the statuses the register had, and gains the assignment and the
          # event of a status this snapshot states differently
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

          # The feed dates no change of status, so the event of one is dated by
          # the snapshot that states the new status
          def events_added(from, to, earlier, snapshot)
            return [] if from == to

            [Unit::Event.new(
              type: TRANSITIONS.dig(from, to) || STATE_CHANGE,
              date: snapshot.at,
              decision: snapshots_of(earlier, snapshot),
              certainty: STATED,
              date_certainty: INFERRED,
            )]
          end

          # A unit the feed dropped: the record the register held, with the
          # status the pair of snapshots infers and the event that concludes
          # it. The feed dates no dissolution and decides none, so the event is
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
              type: CONCLUSION,
              date: snapshot.at,
              decision: snapshots_of(earlier, snapshot),
              certainty: INFERRED,
              date_certainty: INFERRED,
            )
          end

          # The pair of snapshots an event is read from, stated as the document
          # the register read them in: an event holds no source of its own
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
            unit.sources.reverse.find(&:sha256)&.sha256
          end

          # The number ISO gives a unit, read from the record's own identifier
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
