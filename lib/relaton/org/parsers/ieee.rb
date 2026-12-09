# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the organizational structure IEEE SA publishes into unit
      # records: the IEEE SA Standards Board its page states, the five
      # standing committees of the Board their pages state with the parentage
      # their breadcrumbs state, the Industry Connections activities the
      # Groups page lists as current, and the IEEE 802 LAN/MAN Standards
      # Committee its site states with the working groups and technical
      # advisory groups its listing states under it. The societies IEEE SA
      # publishes are stated behind a challenge the site answers a reader
      # with, so a reading reads none of them.
      #
      # The pages state the rosters of the Board and of every committee as
      # tables of the people that hold the posts, and the 802 site states its
      # chair and its staff leads the same way: a record carries none of the
      # people, and the reading sets the rows aside with a count that names
      # nobody. The listing of the Industry Connections states the activities
      # it closed beside the ones it holds as current: the reading carries the
      # current ones, and sets the closed ones aside.
      #
      #   pages = [Ieee::Page.new(url: url, content: html), ...]
      #   units = Relaton::Org::Parsers::Ieee.parse(pages, at: "2026-12-09")
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Ieee.write(units, "register")
      class Ieee
        autoload :Snapshot, "relaton/org/parsers/ieee/snapshot"
        autoload :Record, "relaton/org/parsers/ieee/record"

        SCHEME = "ieee"

        # The body every unit of the register is a unit of, by its site
        SDO = { ref: "https://standards.ieee.org",
                name: "IEEE Standards Association",
                abbreviation: "IEEE SA" }.freeze

        # The register URI the parser mints: one per unit, from the address
        # the site publishes the unit's page at where the page is its own, and
        # from the designation the listing states where it is not — lowercased
        # and stable across snapshots
        UNITS = "https://relaton.org/units/ieee/%<slug>s"

        # The pages a reading reads, in the order the site states them: the
        # page of the Board, the page of each standing committee of the Board,
        # the listing of the Industry Connections and the site of the 802
        # committee
        SASB_URL = "https://standards.ieee.org/about/sasb/"
        SASB_COMMITTEE_URLS = %w[nescom revcom audcom patcom procom]
          .map { |slug| "#{SASB_URL}#{slug}/" }.freeze
        IC_GROUPS_URL = "https://standards.ieee.org/industry-connections/groups/"
        LMSC_URL = "https://www.ieee802.org/"

        # The feeds a record names the pages by
        FEED = "ieee-sasb"
        COMMITTEE_FEED = "ieee-sasb-committee"
        IC_FEED = "ieee-ic-groups"
        LMSC_FEED = "ieee-802"

        # The identifier schemes the identifier_schemes scheme gives a unit of
        # this body: the acronym IEEE gives its boards and its committees, and
        # the project number a working group of the 802 committee is named by
        ACRONYM = "ieee-acronym"
        PROJECT = "ieee-project"

        STATED = "stated"
        INFERRED = "inferred"
        ACTIVE = "active"
        CONCLUSION = "conclusion"
        CONCLUDED = "concluded"

        # One page of the site, as a run fetched it
        Page = Struct.new(:url, :content, keyword_init: true)

        class << self
          #
          # The unit records of one reading of the pages: those the pages
          # state, each with the history its previous record held, then those
          # the pages drop, concluded from the pair of readings
          #
          # @param pages [Array<Relaton::Org::Parsers::Ieee::Page>] the pages
          #   of the reading, in the order they were read
          # @param at [String] when the pages were fetched
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous reading
          # @return [Array<Relaton::Org::Unit>]
          def parse(pages, at:, previous: [])
            snapshot = Snapshot.new(pages, at: at)
            earlier = previous.to_h { |unit| [unit.id, unit] }
            units = stated_of(snapshot, earlier) + dropped_of(earlier, snapshot)
            Parsers::Provenance.stamp(units, at: at, parser: name)
          end

          #
          # Writes the records of a reading as the register's files: one YAML
          # file per unit, named by the part of the register URI the reading
          # minted it from
          #
          # @param units [Array<Relaton::Org::Unit>]
          # @param dir [String] the directory, made where it is absent
          # @return [Array<String>] the paths written
          def write(units, dir)
            FileUtils.mkdir_p(dir)
            units.map do |unit|
              path = File.join(dir, "#{unit.id.rpartition('/').last}.yaml")
              File.write(path, unit.to_yaml)
              path
            end
          end

          # The pages of the standing committees the page of the Board states,
          # in the order it states them
          def committee_pages_in(sasb_page)
            Snapshot.committee_pages_in(sasb_page)
          end

          private

          # The units the pages state, each carrying what the register already
          # held of it; a unit stated here leaves the previous records
          def stated_of(snapshot, earlier)
            snapshot.rows.map do |row|
              unit = Record.new(row, snapshot: snapshot).unit
              carry(earlier.delete(unit.id), unit)
            end
          end

          # The units the pages dropped: those of the previous records that
          # this reading did not state
          def dropped_of(earlier, snapshot)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # A unit the register already held: its record keeps the statuses and
          # the events the register had. The pages state a unit as they stand
          # and date no change of state, so a status this reading states
          # differently needs no event of its own and none is inferred
          def carry(earlier, unit)
            return unit unless earlier

            from = last_status_of(earlier)
            to = last_status_of(unit)
            unit.status = earlier.status + (from == to ? [] : unit.status)
            unit.events = earlier.events
            unit
          end

          def last_status_of(unit)
            unit.status.last&.status
          end

          # A unit the pages dropped: the record the register held, with the
          # status the pair of readings infers and the event that concludes
          # it. The pages date no removal and decide none, so the event is
          # dated by the reading that first missed the unit, and a record that
          # is already concluded is carried as it stands
          def conclude(earlier, snapshot)
            return earlier if last_status_of(earlier) == CONCLUDED

            Parsers::SnapshotRule.conclude(
              earlier, snapshot.at,
              assignment: concluded_assignment_of(snapshot),
              event: conclusion_of(snapshot),
              sources: snapshot.sources
            )
          end

          # The status the pair of readings infers, dated by the later one
          def concluded_assignment_of(snapshot)
            Unit::StatusAssignment.new(
              status: CONCLUDED,
              valid: Unit::Validity.new(from: snapshot.at),
              source: snapshot.sources.first,
              certainty: INFERRED,
            )
          end

          # The event that concludes a unit, decided by the reading itself
          def conclusion_of(snapshot)
            Unit::Event.new(
              type: CONCLUSION, date: snapshot.at,
              decision: Unit::DocumentRef.new(
                ref: nil,
                identifier: "reading sha256:#{snapshot.sha256}",
              ),
              certainty: INFERRED, date_certainty: INFERRED
            )
          end
        end
      end
    end
  end
end
