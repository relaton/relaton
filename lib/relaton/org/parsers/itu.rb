# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the structure ITU publishes per study period
      # (relaton/org-units-research itu.md, relaton/relaton#676) into unit
      # records. ITU states the structure of a study period on its own pages
      # and
      # in its lists application, keyed by the study group and the period, so a
      # reading takes those pages as it fetched them: the study groups of a
      # period and the study groups it terminates, the working parties and the
      # questions a study group's structure states and the other groups it
      # lists there (relaton/relaton#699), the posts its management list
      # states, the scope its mandate states, the mergers a history page
      # states, the focus groups in operation and those that completed their
      # activities, and the groups ITU-R has disbanded.
      #
      # ITU-T and ITU-R are two registers of one body: a run reads the pages of
      # one sector and writes one register, and a unit's register URI is minted
      # in that register alone. The study period is the period of every status,
      # post and scope assignment a structure states, and never of the
      # identity:
      # a study group keeps one register URI across the periods that state it,
      # however each of them spells it.
      #
      #   pages = {
      #     index: [Itu::Page.new(url: url, content: html)],
      #     structures: [Itu::Page.new(...)],
      #   }
      #   units = Relaton::Org::Parsers::Itu.parse(pages, at: "2026-12-05",
      #                                            sector: "itu-t",
      #                                            previous: register)
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Itu.write(units, "register")
      #
      # A unit the new snapshot no longer states is concluded from the pair of
      # snapshots, as the other parsers conclude it, and a unit whose status
      # changed between them gains the event.
      class Itu
        autoload :Snapshot, "relaton/org/parsers/itu/snapshot"
        autoload :Record, "relaton/org/parsers/itu/record"

        # One page as a run fetched it: where it was read and what it held
        Page = Struct.new(:url, :content, keyword_init: true)

        # The body the vocabularies hold ITU's own terms under, and the body
        # every unit of both registers is a unit of
        SCHEME = "itu"
        SDO = { ref: "https://www.itu.int", name: "ITU" }.freeze

        # The two registers, each named by the sector whose units it holds. A
        # study group's parent is its sector, held as an organization and not
        # as
        # a unit (relaton/relaton#661, ruling 2)
        SECTORS = {
          "itu-t" => {
            organization: "https://relaton.org/orgs/itu-t",
            abbreviation: "ITU-T",
            name: "Telecommunication Standardization Sector",
          },
          "itu-r" => {
            organization: "https://relaton.org/orgs/itu-r",
            abbreviation: "ITU-R",
            name: "Radiocommunication Sector",
          },
        }.freeze

        # The register URIs the parser mints: one per unit from the acronym its
        # page states, and one per study group from the number ITU states it by
        # in every period, because the pages spell a study group by acronym in
        # one period and by name in the next
        UNITS = "https://relaton.org/units/%<sector>s/%<slug>s"
        STUDY_GROUP = "sg%<number>s"
        STUDY_GROUP_LETTERS = "SG"

        # A year, as a page states a period and a date by
        YEARS = /\d{4}/

        # The identifier scheme of a unit, by the register and by the word its
        # page states its kind with: the acronym's letters where the page
        # prints
        # an acronym, and the kind's own words where it prints none. A unit
        # whose
        # word the table holds no scheme for carries its notation with none
        IDENTIFIER_SCHEMES = {
          "itu-t" => {
            "SG" => "itu-t-sg", "Study Group" => "itu-t-sg",
            "WP" => "itu-t-wp", "Working Party" => "itu-t-wp",
            "Q" => "itu-t-q", "Question" => "itu-t-q",
            "FG" => "itu-fg", "Focus Group" => "itu-fg"
          },
          "itu-r" => {
            "SG" => "itu-r-sg", "Study Group" => "itu-r-sg",
            "WP" => "itu-r-wp", "Working Party" => "itu-r-wp",
            "TG" => "itu-r-tg", "Task Group" => "itu-r-tg",
            "JTG" => "itu-r-jtg", "Joint Task Group" => "itu-r-jtg"
          },
        }.freeze

        # The parent a study group has: its sector, held as an organization and
        # not
        # as a unit, which a row states in place of a unit's register URI
        SECTOR = :sector

        STATED = "stated"
        INFERRED = "inferred"
        ACTIVE = "active"
        CONCLUDED = "concluded"
        REPLACED = "replaced"
        MERGER = "merger"
        STATE_CHANGE = "state-change"
        FORMATION = "formation"
        CONCLUSION = "conclusion"

        class << self
          #
          # The unit records of one reading of a sector's pages: those this
          # snapshot states, each with the history its previous record held,
          # then those it drops, concluded from the pair of snapshots
          #
          # @param pages [Hash{Symbol =>
          # Array<Relaton::Org::Parsers::Itu::Page>}]
          #   the pages by the class of page: +index+, +structures+,
          #   +managements+, +mandates+, +histories+, +focus_groups+,
          #   +concluded+ and +disbanded+
          # @param at [String] when the pages were fetched
          # @param sector [String] the register the pages state units of,
          #   +itu-t+ or +itu-r+
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot
          # @return [Array<Relaton::Org::Unit>]
          def parse(pages, at:, sector:, previous: [])
            snapshot = Snapshot.new(pages, at: at, sector: sector)
            earlier = previous.to_h { |unit| [unit.id, unit] }
            units = stated_of(snapshot, earlier) + dropped_of(earlier, snapshot)
            Parsers::Provenance.stamp(units, at: at, parser: name)
          end

          #
          # Writes the records of a snapshot as the register's files: one YAML
          # file per unit, named by the last segment of its register URI
          #
          # @param units [Array<Relaton::Org::Unit>]
          # @param dir [String] the directory, made where it is absent
          # @return [Array<String>] the paths written
          def write(units, dir)
            FileUtils.mkdir_p(dir)
            units.map do |unit|
              path = File.join(dir, "#{File.basename(unit.id)}.yaml")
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
              carry(earlier.delete(unit.id), unit, snapshot)
            end
          end

          # The units the snapshot dropped: those of the previous records that
          # this snapshot did not state
          def dropped_of(earlier, snapshot)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # A unit the register already held: the assignments this snapshot
          # states are the ones it read for the periods it read, so the record
          # keeps the assignments of the periods it did not read again, and
          # gains the event of a status this snapshot states differently
          def carry(earlier, unit, snapshot)
            return unit unless earlier

            unit.status = carried_status_of(earlier, unit) + unit.status
            unit.events = carried_events_of(earlier, unit) +
              events_added(earlier, unit, snapshot)
            unit
          end

          # The events of the previous record and the ones this snapshot
          # states, each
          # once: a page that states a merger states the same merger at every
          # reading, and a record keeps the events of the readings before it
          def carried_events_of(earlier, unit)
            (earlier.events + unit.events).uniq do |event|
              [event.type, event.date, event.certainty,
               event.predecessors.map(&:ref), event.successors.map(&:ref),
               event.decided_by&.abbreviation]
            end
          end

          # The assignments of the previous record whose period this snapshot
          # states nothing about
          def carried_status_of(earlier, unit)
            periods = unit.status.map(&:period)
            earlier.status.reject do |assignment|
              periods.include?(assignment.period)
            end
          end

          # The event of a status this snapshot states and the previous one
          # stated differently: ITU dates no change of status, so the event is
          # dated by the snapshot that states the status it reached
          def events_added(earlier, unit, snapshot)
            from = last_status_of(earlier)
            to = last_status_of(unit)
            return [] if from == to

            [Unit::Event.new(
              type: STATE_CHANGE, date: snapshot.at,
              decision: snapshots_of(earlier, snapshot), certainty: STATED,
              date_certainty: INFERRED
            )]
          end

          def last_status_of(unit)
            unit.status.last&.status
          end

          # A unit the snapshot dropped: the record the register held, with the
          # status the pair of snapshots infers and the event that concludes
          # it.
          # ITU dates no termination, so the event is dated by the snapshot
          # that
          # first missed the unit, and a record that is already concluded is
          # carried as it stands
          def conclude(earlier, snapshot)
            return earlier if last_status_of(earlier) == CONCLUDED

            Parsers::SnapshotRule.conclude(
              earlier, snapshot.at,
              assignment: concluded_assignment_of(snapshot),
              event: conclusion_of(earlier, snapshot)
            )
          end

          # The status the pair of snapshots infers, dated by the later one and
          # read
          # from the reading that missed the unit, which its digest identifies
          def concluded_assignment_of(snapshot)
            Unit::StatusAssignment.new(
              status: CONCLUDED,
              valid: Unit::Validity.new(from: snapshot.at),
              source: snapshot.reading_source,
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
              ref: snapshot.page,
              identifier: "previous sha256:#{digest_of(earlier)}; " \
                          "current sha256:#{snapshot.sha256}",
            )
          end

          # The digest of the snapshot a previous record was last read from,
          # where the record states one
          def digest_of(unit)
            unit.sources.reverse.find(&:sha256)&.sha256
          end
        end
      end
    end
  end
end
