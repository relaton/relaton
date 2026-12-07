# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the IEC list of committees
      # (relaton/org-units-research iec.md, relaton/relaton#674) into unit
      # records: the technical committees with the subcommittees and the
      # technical areas under them, the project committees, the systems
      # committees, the CISPR subcommittees and the joint technical committees
      # IEC holds with ISO, then the disbanded table, whose status is one of
      # Disbanded, Transformed and Obsolete and whose remark carries the
      # successor and sometimes the decision and its date. The list states no
      # working group, no member, no secretariat and no date a standing unit
      # was formed on, and the record says so by stating none of them.
      #
      # The list is published as a page and states its rows as HTML, so this
      # reader takes them in the form the page states them, one object per
      # body: the reference as the page prints it, the body it is under as the
      # ordering key of its row states it, the title, the internal identifier
      # the dashboard link of its row carries, and the status and the remark
      # where the row is one of the disbanded table.
      #
      # A unit the new snapshot no longer states is concluded from the pair of
      # snapshots, because the list states no unit it drops.
      #
      #   units = Relaton::Org::Parsers::Iec.parse(File.read("list.json"),
      #                                            at: "2026-07-15",
      #                                            previous: register)
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Iec.write(units, "register")
      class Iec
        autoload :Snapshot, "relaton/org/parsers/iec/snapshot"
        autoload :Record, "relaton/org/parsers/iec/record"

        SCHEME = "iec"

        # The list, as a record names it and where it is published
        FEED = "iec-committee-list"
        LIST_URL = "https://www.iec.ch/technical-committees-and-subcommittees"

        REFERENCE_SCHEME = "iec-reference"
        ORG_ID_SCHEME = "iec-org-id"

        # The scheme the register of ISO holds the reference of a joint
        # committee by: a unit both registers state has one record at the index,
        # which resolves the two records by this identifier
        ISO_REFERENCE_SCHEME = "iso-reference"

        # The register URIs the parser mints: one per unit from the internal
        # identifier the list gives it, else from its reference; one per body a
        # joint committee is a committee of, and for IEC itself over a root,
        # which the register holds as an organization and not as a unit
        UNITS = "https://relaton.org/units/iec/%<id>s"
        ORGANIZATIONS = "https://relaton.org/orgs/%<body>s"

        STATED = "stated"
        INFERRED = "inferred"
        ACTIVE = "active"
        REPLACED = "replaced"
        STATE_CHANGE = "state-change"
        CONCLUSION = "conclusion"
        CONCLUDED = "concluded"

        class << self
          #
          # The unit records of one reading of the list: those this snapshot
          # states, each with the history its previous record held, then those
          # it drops, concluded from the pair of snapshots
          #
          # @param content [String] the rows of the list, a JSON array
          # @param at [String] when the list was read
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot
          # @return [Array<Relaton::Org::Unit>]
          def parse(content, at:, previous: [])
            snapshot = Snapshot.new(content, at: at)
            earlier = previous.to_h { |unit| [unit.object_id, unit] }
            units = stated_of(snapshot, earlier) + dropped_of(earlier, snapshot)
            Parsers::Provenance.stamp(units, at: at, parser: name)
          end

          #
          # Writes the records of a snapshot as the register's files: one YAML
          # file per unit, named by the part of its register URI that is its own
          #
          # @param units [Array<Relaton::Org::Unit>]
          # @param dir [String] the directory, made where it is absent
          # @return [Array<String>] the paths written
          def write(units, dir)
            FileUtils.mkdir_p(dir)
            units.map do |unit|
              path = File.join(dir, "#{segment_of(unit)}.yaml")
              File.write(path, unit.to_yaml)
              path
            end
          end

          private

          # The units this snapshot states, each carrying what the register
          # already held of it; a unit stated here leaves the previous records
          def stated_of(snapshot, earlier)
            keys = keys_by_unit(earlier)
            snapshot.rows.map do |row|
              unit = Record.new(row, snapshot: snapshot).unit
              carry(take(earlier, keys, row), unit, snapshot)
            end
          end

          # The units the list dropped: those of the previous records that this
          # snapshot did not state
          def dropped_of(earlier, snapshot)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # The previous records by every key one is held by
          def keys_by_unit(earlier)
            earlier.values.each_with_object({}) do |unit, keys|
              keys_of(unit).each { |key| keys[key] = unit.object_id }
            end
          end

          # The previous record of a unit this snapshot states, by the internal
          # identifier the row carries and else by the reference, which the list
          # states in both of its tables; a record taken here leaves the
          # records the snapshot drops
          def take(earlier, keys, row)
            identifier = keys.delete(row["id"]) || keys.delete(row["reference"])
            identifier && earlier.delete(identifier)
          end

          # A unit the register already held: the record keeps the register URI
          # and the internal identifier it was first minted under, where the
          # list no longer states the identifier, and keeps the statuses and the
          # events the register held. A row of the disbanded table states the
          # event that ended its unit itself, so the record states the history
          # and the previous record adds the status the unit held before; an
          # active row states no event, so a status the snapshots state
          # differently gains the event the pair of them infers.
          def carry(earlier, unit, snapshot)
            return unit unless earlier

            identified(unit, earlier)
            from = last_status_of(earlier)
            to = last_status_of(unit)
            unit.status = earlier.status + (from == to ? [] : unit.status)
            unit.events = earlier.events + events_added(from, to, earlier, unit,
                                                        snapshot)
            unit
          end

          # A unit the list states no internal identifier for keeps the register
          # URI and the identifier the register minted it under: the list prints
          # the identifier in its table of current committees alone, so a unit
          # it moves into the disbanded table would otherwise take a second URI
          def identified(unit, earlier)
            return unit if org_id_of(unit)

            unit.id = earlier.id
            unit.identifiers = unit.identifiers + org_identifiers(earlier)
            unit
          end

          # The events a change of status adds: those the record states itself
          # where it states any, and else the change of state the pair of
          # snapshots infers, dated by the snapshot that states the new status
          def events_added(from, to, earlier, unit, snapshot)
            return [] if from == to
            return unit.events if unit.events.any?

            [Unit::Event.new(
              type: STATE_CHANGE, date: snapshot.at,
              decision: snapshots_of(earlier, snapshot), certainty: STATED,
              date_certainty: INFERRED
            )]
          end

          def last_status_of(unit)
            unit.status.last&.status
          end

          # A unit the new snapshot dropped: the record the register held, with
          # the status the pair of snapshots infers and the event that concludes
          # it. The list states neither the unit nor a date, so the event is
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
              ref: LIST_URL,
              identifier: "previous sha256:#{digest_of(earlier)}; " \
                          "current sha256:#{snapshot.sha256}",
            )
          end

          # The digest of the snapshot a previous record was last read from,
          # where the record states one
          def digest_of(unit)
            unit.sources.reverse.find(&:sha256)&.sha256
          end

          # The keys a previous record is held by: the part of its register URI
          # that is its own, and the reference the list gives it
          def keys_of(unit)
            [segment_of(unit), reference_of(unit)].compact
          end

          def segment_of(unit)
            unit.id[%r{/([^/]+)\z}, 1]
          end

          def reference_of(unit)
            unit.identifiers
              .find { |identifier| identifier.scheme == REFERENCE_SCHEME }
              &.notation
          end

          def org_id_of(unit)
            unit.identifiers
              .find { |identifier| identifier.scheme == ORG_ID_SCHEME }
          end

          def org_identifiers(unit)
            unit.identifiers.select do |identifier|
              identifier.scheme == ORG_ID_SCHEME
            end
          end
        end
      end
    end
  end
end
