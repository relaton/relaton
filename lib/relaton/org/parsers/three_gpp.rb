# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the 3GPP site into unit records
      # (relaton/org-units-research 3gpp.md, relaton/relaton#675): the Project
      # Coordination Group, the Technical Specification Groups and the working
      # groups, the ad hoc groups and the Mobile Competence Centre the pages of
      # the site list, the closed groups the page of the closed groups lists
      # with the closure it states, and the officers of every group whose
      # history of officials was read. 3GPP is the only body examined that
      # publishes the validity of every post: the history of officials of a
      # group dates the election and the end of the term of each of its
      # officers, and writes "(current)" where the term is open.
      #
      # The pages are HTML tables and page-builder markup that the site
      # serializes no other way, so a reading takes them as rows: one content
      # per page, holding the page, the word it states for the status of the
      # groups it lists and one row per group; and one content per history of
      # officials, holding the page, the code it names the group by and one row
      # per officer with the fields the page shows. The step from a page to its
      # rows is not carried here.
      #
      # The site states no formation of a unit and decides no closure, and
      # keeps a closed group published on the page of the closed groups, so the
      # fact a pair of snapshots infers is the one a reading cannot: a unit
      # that leaves every page is concluded.
      #
      #   units = Relaton::Org::Parsers::ThreeGpp.parse(pages, at: "2026-12-06",
      #                                                  officials: histories,
      #                                                  previous: register)
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::ThreeGpp.write(units, "register")
      class ThreeGpp
        autoload :Snapshot, "relaton/org/parsers/three_gpp/snapshot"
        autoload :Record, "relaton/org/parsers/three_gpp/record"

        SCHEME = "3gpp"

        # The two feeds a reading reads, as a record names them: the pages
        # that list the groups of the body, and the history of officials of one
        # group, which the site states per group in the page its code keys
        GROUPS = "3gpp-groups-page"
        GROUPS_URL = "https://www.3gpp.org/3gpp-groups"
        OFFICIALS = "3gpp-officials-history"
        OFFICIALS_URL =
          "https://www.3gpp.org/dynareport?code=TSG-WG--%<code>s" \
          "--officialsHistory.htm"

        # The schemes the identifier_schemes scheme gives a 3GPP unit: the code
        # the officials page names the group by, the acronym of a TSG, and the
        # key of its URL
        CODE = "3gpp-wg-code"
        TSG = "3gpp-tsg"
        URL_CODE = "3gpp-url-code"

        # The status of a group the site lists as at work, which it states no
        # word for; the word the page of the closed groups states for its own
        # groups the status scheme holds
        ACTIVE = "active"

        # What the history of officials writes where the term of a post is open
        CURRENT = "(current)"

        STATED = "stated"
        INFERRED = "inferred"
        CONCLUSION = "conclusion"
        CONCLUDED = "concluded"

        class << self
          #
          # The unit records of one reading of the site: those its pages state,
          # each with the history its previous record held, then those they
          # drop, concluded from the pair of snapshots
          #
          # @param pages [Array<String>] the pages read, one content per page
          # @param at [String] when the pages were fetched
          # @param officials [Array<String>] the history of officials of the
          #   groups whose officers were read, one content per page
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot
          # @return [Array<Relaton::Org::Unit>]
          def parse(pages, at:, officials: [], previous: [])
            snapshot = Snapshot.new(pages, at: at, officials: officials)
            earlier = previous.to_h { |unit| [acronym_of(unit), unit] }
            units = stated_of(snapshot, earlier) + dropped_of(earlier, snapshot)
            Parsers::Provenance.stamp(units, at: at, parser: name)
          end

          #
          # Writes the records of a snapshot as the register's files: one YAML
          # file per unit, named by the acronym the site gives it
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

          # The units the pages state, each carrying what the register already
          # held of it; a unit a page states leaves the previous records
          def stated_of(snapshot, earlier)
            snapshot.rows.map do |row, reading|
              unit = Record.new(row, reading: reading, snapshot: snapshot).unit
              carry(earlier.delete(row["acronym"]), unit)
            end
          end

          # The units the pages no longer state: those of the previous records
          # that this reading did not state
          def dropped_of(earlier, snapshot)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # A unit the register already held: where this reading states a
          # status the previous record did not, the record keeps the
          # assignments and the events the register held and gains the ones the
          # reading states, which date the change the site dates; where it
          # states the same status, the register keeps what it held, because
          # the site states the same facts again and dates no change
          def carry(earlier, unit)
            return unit unless earlier

            changed = last_status_of(earlier) != last_status_of(unit)
            unit.status = earlier.status + (changed ? unit.status : [])
            unit.events = earlier.events + (changed ? unit.events : [])
            unit
          end

          def last_status_of(unit)
            unit.status.last&.status
          end

          # A unit the pages no longer state: the record the register held,
          # with the status the pair of snapshots infers and the event that
          # concludes it. The site states a closure where it states one, so a
          # unit that leaves every page is concluded by the snapshot that first
          # missed it, and a record that is already concluded is carried as it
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
              decision: snapshots_of(earlier, snapshot), certainty: INFERRED,
              date_certainty: INFERRED
            )
          end

          # The pair of snapshots an inferred event is read from, stated as the
          # document the register read them in: an event holds no source of its
          # own
          def snapshots_of(earlier, snapshot)
            Unit::DocumentRef.new(
              ref: GROUPS_URL,
              identifier: "previous sha256:#{digest_of(earlier)}; " \
                          "current sha256:#{snapshot.sha256}",
            )
          end

          # The digest of the snapshot a previous record was last read from,
          # where the record states one
          def digest_of(unit)
            unit.sources.reverse.find { |source| source.feed == GROUPS }&.sha256
          end

          # The acronym the site gives a unit, read from the record's own
          # abbreviation
          def acronym_of(unit)
            unit.abbreviations.first.text
          end
        end
      end
    end
  end
end
