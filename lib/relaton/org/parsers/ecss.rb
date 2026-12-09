# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the organization the ECSS site publishes into unit records: the
      # Steering Board and the Technical Authority the composition page names,
      # the discipline groups the TA Area Responsibles and Discipline Focal
      # Points page tabulates, and the branches the news of the I-Branch
      # enumerates. A record states the names and the abbreviations the pages
      # print, the status the composition states — the site publishes no
      # register of states and every body it lists it lists as its own — the
      # parents the pages state, and the members the boards' pages state as
      # the organizations the seats belong to, the site naming a person for
      # every seat and the record carrying none of the persons. The site
      # states the working groups only as several, and states the Technical
      # Authority's seats under the Steering Board nowhere: a record carries
      # neither, and the reading sets aside what it holds no unit for
      # (Relaton::Org::Parsers::Ecss::Snapshot#set_aside).
      #
      # A unit the site drops is concluded from the pair of snapshots, and a
      # unit whose status changed between them gains the event, because the
      # site states neither:
      #
      #   units = Relaton::Org::Parsers::Ecss.parse(pages, at: "2026-12-09",
      #                                             previous: register)
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Ecss.write(units, "register")
      class Ecss
        autoload :Snapshot, "relaton/org/parsers/ecss/snapshot"
        autoload :Record, "relaton/org/parsers/ecss/record"

        SCHEME = "ecss"

        # Where the pages are published
        BASE = "https://ecss.nl"

        # The pages a reading holds, keyed as the parse takes them, each with
        # the feed a record names and the path it is published at
        PAGES = {
          "organization" =>
            { feed: "ecss-organization", path: "/organization/" },
          "members" =>
            { feed: "ecss-members", path: "/organization/members/" },
          "steering-board" =>
            { feed: "ecss-steering-board",
              path: "/organization/steering-board/" },
          "technical-authority" =>
            { feed: "ecss-technical-authority",
              path: "/organization/technical-authority/" },
          "ta-area-responsibles" =>
            { feed: "ecss-taar-difp",
              path: "/organization/ta-area-responsibles/" },
          "branches" =>
            { feed: "ecss-branches", path: "/news/i-branch-is-born/" },
        }.freeze

        # The register URIs the parser mints: one per unit from the key the
        # reading gives it, stable across snapshots; the body itself and its
        # member organizations, which the register holds as organizations and
        # not as units
        UNITS = "https://relaton.org/units/ecss/%<key>s"
        ORGANIZATION = "https://relaton.org/orgs/ecss"
        MEMBER = "https://relaton.org/orgs/ecss/members/%<slug>s"

        # The identifier schemes the identifier_schemes scheme gives a unit of
        # this body, and the kinds of unit each belongs to
        SLUG = "ecss-slug"
        DISCIPLINE = "ecss-discipline"
        BRANCH = "ecss-branch"
        ABBREVIATION = "ecss-abbr"

        STATED = "stated"
        INFERRED = "inferred"
        STATE_CHANGE = "state-change"
        CONCLUSION = "conclusion"
        CONCLUDED = "concluded"

        # The event a change of status between two snapshots is, where the
        # shared vocabulary names the change
        TRANSITIONS = {
          "active" => { "suspended" => "suspension",
                        "concluded" => "conclusion" },
          "suspended" => { "active" => "resumption",
                           "concluded" => "conclusion" },
        }.freeze

        class << self
          #
          # The unit records of one reading of the pages: those this snapshot
          # states, each with the history its previous record held, then those
          # it drops, concluded from the pair of snapshots
          #
          # @param contents [Hash{String => String}] the pages, by the key the
          #   parser names each
          # @param at [String] when the pages were fetched
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot
          # @return [Array<Relaton::Org::Unit>]
          def parse(contents, at:, previous: [])
            snapshot = Snapshot.new(contents, at: at)
            earlier = previous.to_h { |unit| [key_of(unit), unit] }
            units = stated_of(snapshot, earlier) + dropped_of(earlier, snapshot)
            Parsers::Provenance.stamp(units, at: at, parser: name)
          end

          #
          # Writes the records of a snapshot as the register's files: one YAML
          # file per unit, named by the key the reading gives it
          #
          # @param units [Array<Relaton::Org::Unit>]
          # @param dir [String] the directory, made where it is absent
          # @return [Array<String>] the paths written
          def write(units, dir)
            FileUtils.mkdir_p(dir)
            units.map do |unit|
              path = File.join(dir, "#{key_of(unit)}.yaml")
              File.write(path, unit.to_yaml)
              path
            end
          end

          private

          # The units this snapshot states, each carrying what the register
          # already held of it; a unit stated here leaves the previous records
          def stated_of(snapshot, earlier)
            snapshot.rows.map do |row|
              unit = Record.new(row, snapshot: snapshot).unit
              carry(earlier.delete(row["key"]), unit, snapshot)
            end
          end

          # The units the site dropped: those of the previous records that
          # this snapshot did not state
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

          # The event of a change of status between two snapshots, which the
          # site states the new status and never the change: the event is
          # dated by the snapshot that states the new status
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

          # A unit the site dropped: the record the register held, with the
          # status the pair of snapshots infers and the event that concludes
          # it. The site dates no conclusion and decides none, so the event is
          # dated by the snapshot that first missed the unit, and a record
          # that is already concluded is carried as it stands
          def conclude(earlier, snapshot)
            return earlier if last_status_of(earlier) == CONCLUDED

            Parsers::SnapshotRule.conclude(
              earlier, snapshot.at,
              assignment: concluded_assignment_of(snapshot),
              event: conclusion_of(earlier, snapshot),
              sources: snapshot.sources
            )
          end

          # The status the pair of snapshots infers, dated by the later one
          def concluded_assignment_of(snapshot)
            Unit::StatusAssignment.new(
              status: CONCLUDED,
              valid: Unit::Validity.new(from: snapshot.at),
              source: snapshot.sources.first,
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

          # The pair of snapshots an event is read from, stated as the
          # document the register read them in: an event holds no source of
          # its own
          def snapshots_of(earlier, snapshot)
            Unit::DocumentRef.new(
              ref: BASE,
              identifier: "previous sha256:#{digest_of(earlier)}; " \
                          "current sha256:#{snapshot.sha256}",
            )
          end

          # The digest of the snapshot a previous record was last read from,
          # where the record states one
          def digest_of(unit)
            unit.sources.reverse.find(&:sha256)&.sha256
          end

          # The key the reading gives a unit, read from the unit's own
          # register URI
          def key_of(unit)
            unit.id.split("/").last
          end
        end
      end
    end
  end
end
