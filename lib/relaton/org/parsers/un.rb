# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the organizational structure the United Nations and its Economic
      # Commission for Europe (UNECE) publish into unit records: the six
      # principal organs the UN states on its main bodies page, the subsidiary
      # organs of the General Assembly its five category pages state with the
      # resolutions that established them, the UNECE governing bodies and
      # sectoral committees its governing bodies page states, the Inland
      # Transport Committee's subsidiary bodies its terms-of-reference page
      # states with their symbols, and UN/CEFACT with its Plenary and Bureau
      # and the terms of reference that establish the Centre's structure.
      #
      # The pages state no register of their own: a run reads the pages as they
      # were fetched, and every record carries the page or pages it was read
      # from, with the time of the reading and the digest of what each page
      # held. The pages state no officer, and no record carries one: a page
      # that names the members of a bureau names persons, and the register
      # holds units, not posts held.
      #
      #   pages = {
      #     main_bodies: [Un::Page.new(url: url, content: html)],
      #     ga_boards: [Un::Page.new(...)],
      #     ...
      #   }
      #   units = Relaton::Org::Parsers::Un.parse(pages, at: "2026-12-09")
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Un.write(units, "register")
      class Un
        autoload :Snapshot, "relaton/org/parsers/un/snapshot"
        autoload :Record, "relaton/org/parsers/un/record"

        # One page as a run fetched it: where it was read and what it held
        Page = Struct.new(:url, :content, keyword_init: true)

        # The body every unit of the register is a unit of, by its site
        SCHEME = "un"
        SDO = { ref: "https://www.un.org", name: "United Nations" }.freeze

        # The register URI the parser mints: one per unit, from the official
        # designation the UN gives it where the parser states one, and from its
        # name where the pages state none. A designation keeps the
        # spelling the
        # page or the UN's own designations give it
        UNITS = "https://relaton.org/units/un/%<slug>s"

        # The pages a reading reads, by the name a source states each under
        # and the address each is published at
        PAGES = {
          "un-main-bodies" => "https://www.un.org/en/about-us/main-bodies",
          "un-ga-boards" =>
            "https://www.un.org/en/ga/about/subsidiary/boards.shtml",
          "un-ga-commissions" =>
            "https://www.un.org/en/ga/about/subsidiary/commissions.shtml",
          "un-ga-committees" =>
            "https://www.un.org/en/ga/about/subsidiary/committees.shtml",
          "un-ga-councils" =>
            "https://www.un.org/en/ga/about/subsidiary/councils.shtml",
          "un-ga-other" =>
            "https://www.un.org/en/ga/about/subsidiary/other.shtml",
          "unece-governing-bodies" => "https://unece.org/governing-bodies",
          "unece-itc-terms-of-reference" =>
            "https://unece.org/transport/terms-reference",
          "unece-cefact-introduction" =>
            "https://unece.org/trade/uncefact/introduction",
          "unece-cefact-bureau" => "https://unece.org/trade/uncefact/bureau",
          "unece-cefact-plenary" =>
            "https://unece.org/trade/cefact/uncefact-31st-plenary",
          "unece-cefact-terms-of-reference" =>
            "https://unece.org/trade/uncefact/" \
            "policiesprocedures-and-termsreference",
        }.freeze

        # The official designations of the principal organs, which the main
        # bodies page states the names of and the UN designates:
        # the General Assembly (GA), the Security Council (SC), the Economic
        # and Social Council (ECOSOC), the Trusteeship Council (TC) and the
        # International Court of Justice (ICJ). The UN Secretariat states no
        # short designation and carries none
        ORGAN_DESIGNATIONS = {
          "General Assembly" => "GA",
          "Security Council" => "SC",
          "Economic and Social Council" => "ECOSOC",
          "Trusteeship Council" => "TC",
          "International Court of Justice" => "ICJ",
        }.freeze

        # The body code of the Economic Commission for Europe, which the
        # un-body-code scheme records, and the designation the ITC and
        # UN/CEFACT state
        ECE_CODE = "ECE"
        ITC_CODE = "ITC"
        CEFACT_CODE = "CEFACT"

        # The kind of the Centre, in the words the kinds scheme holds the
        # register's own row for it under
        CEFACT_KIND = "UN/CEFACT — United Nations Centre for Trade " \
                      "Facilitation and Electronic Business, with its " \
                      "Plenary and Bureau"

        # The kind of the Commission, in the words the kinds scheme holds the
        # register's own row for the regional commission under
        ECE_KIND = "Regional Commission"

        # The kind of a UNECE sectoral committee, in the words its governing
        # bodies page states over the committees: Sectoral Committees
        SECTOR_KIND = "Sector committee"

        # The code each specialized section states in parentheses, a symbol of
        # its own under the organ-symbol scheme
        SECTION_CODES = /\((GE\.\d+)\)\z/

        STATED = "stated"
        INFERRED = "inferred"
        ACTIVE = "active"
        CONCLUDED = "concluded"
        FORMATION = "formation"
        CONCLUSION = "conclusion"

        class << self
          #
          # The unit records of one reading of the pages: those the pages
          # state, each with the history its previous record held, then those
          # the reading drops, concluded from the pair of readings
          #
          # @param sources [Hash{Symbol => Array<Relaton::Org::Parsers::Un::Page>}]
          #   the pages by the class of page
          # @param at [String] when the pages were fetched
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous reading
          # @return [Array<Relaton::Org::Unit>]
          def parse(sources, at:, previous: [])
            snapshot = Snapshot.new(sources, at: at)
            earlier = previous.to_h { |unit| [unit.id, unit] }
            units = stated_of(snapshot, earlier) + dropped_of(earlier, snapshot)
            Parsers::Provenance.stamp(units, at: at, parser: name)
          end

          #
          # Writes the records of a reading as the register's files: one YAML
          # file per unit, named by the last part of the register URI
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

          private

          # The units the pages state, each carrying what the register already
          # held of it; a unit stated here leaves the previous records
          def stated_of(snapshot, earlier)
            snapshot.rows.map do |row|
              unit = Record.new(row, snapshot: snapshot).unit
              carry(earlier.delete(unit.id), unit)
            end
          end

          # The units the reading dropped: those of the previous records that
          # this reading did not state
          def dropped_of(earlier, snapshot)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # A unit the register already held: its record keeps the statuses and
          # the events the register had, and adds the ones the reading states
          # afresh. The pages date no change of status, so a status they state
          # differently needs no event of its own and none is inferred
          def carry(earlier, unit)
            return unit unless earlier

            carry_statuses(earlier, unit)
            unit.events = earlier.events + added_events_of(earlier, unit)
            unit.sources = (unit.sources + earlier.sources).uniq(&:page)
            unit.parents = earlier.parents if unit.parents.empty?
            unit
          end

          # The statuses of a unit the register already held, with the one
          # the reading states afresh where it states a different one
          def carry_statuses(earlier, unit)
            from = last_status_of(earlier)
            to = last_status_of(unit)
            unit.status = earlier.status + (from == to ? [] : unit.status)
          end

          # The events a reading states that the previous records state none
          # of: the pages state what established a unit and what changed it
          # every reading over, so an event the register holds is one event
          # whatever reading states it
          def added_events_of(earlier, unit)
            unit.events.reject do |event|
              earlier.events.any? do |held|
                event_key_of(held) == event_key_of(event)
              end
            end
          end

          def event_key_of(event)
            [event.type, event.date, event.certainty,
             event.decision&.identifier]
          end

          def last_status_of(unit)
            unit.status.last&.status
          end

          # A unit the reading dropped: the record the register held, with the
          # status the pair of readings infers and the event that concludes
          # it. The pages date no removal, so the event is dated by the reading
          # that first missed the unit, and a record that is already concluded
          # is carried as it stands
          def conclude(earlier, snapshot)
            return earlier if last_status_of(earlier) == CONCLUDED

            Parsers::SnapshotRule.conclude(
              earlier, snapshot.at,
              assignment: concluded_assignment_of(snapshot),
              event: conclusion_of(earlier, snapshot),
              sources: [snapshot.reading_source]
            )
          end

          # The status the pair of readings infers, dated by the later one
          def concluded_assignment_of(snapshot)
            Unit::StatusAssignment.new(
              status: CONCLUDED,
              valid: Unit::Validity.new(from: snapshot.at),
              source: snapshot.reading_source,
              certainty: INFERRED,
            )
          end

          def conclusion_of(_earlier, snapshot)
            Unit::Event.new(
              type: CONCLUSION,
              date: snapshot.at,
              decision: Unit::DocumentRef.new(
                ref: nil,
                identifier: "reading sha256:#{snapshot.sha256}",
              ),
              certainty: INFERRED,
              date_certainty: INFERRED,
            )
          end
        end
      end
    end
  end
end
