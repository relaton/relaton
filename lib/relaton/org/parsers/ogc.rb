# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the working groups the OGC site publishes
      # (relaton/org-units-research ogc.md, relaton/relaton#677) into unit
      # records: the Standards Working Groups and the Domain Working Groups,
      # each a page of the site's own, read through its WordPress REST API. A
      # record states a group's title, its slug, the number the site gives the
      # page, the terms of its area and the dates the page was published and
      # modified. It states no state, no vote, no roster and no chair: the
      # procedures name the states (05-020r27: persistent, inactive, disband)
      # and give the Technical Committee the vote on the continuation of a
      # subgroup, and the site publishes none of that as a register. The record
      # therefore states the state the procedures give a subgroup that has not
      # elected otherwise, with the certainty of an inference, and states a
      # state, a vote and a roster only where a reading holds them
      # (Relaton::Org::Parsers::Ogc::Record).
      #
      # A group the site drops is concluded from the pair of snapshots, and a
      # group whose state changed between them gains the event, because the site
      # states neither:
      #
      #   units = Relaton::Org::Parsers::Ogc.parse(swgs, dwgs, at: "2026-12-05",
      #                                             swg_areas: tags,
      #                                             dwg_areas: tags,
      #                                             previous: register)
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Ogc.write(units, "register")
      class Ogc
        autoload :Snapshot, "relaton/org/parsers/ogc/snapshot"
        autoload :Record, "relaton/org/parsers/ogc/record"

        SCHEME = "ogc"

        # Where the two registers are read
        BASE = "https://www.ogc.org"

        # The two registers the site publishes, one per kind of working group,
        # keyed by the post type its records state: the term the kinds scheme
        # holds for the kind of unit a record of that type is, the feed a record
        # names and where it is published, and the vocabulary its area is stated
        # by reference into, which a reading takes beside it
        REGISTERS = {
          "standards-working-gr" => {
            kind: "Standards Working Group",
            feed: "ogc-rest-swg",
            page: "#{BASE}/wp-json/wp/v2/standards-working-gr",
            areas: "ogc-rest-swg-area",
            areas_page: "#{BASE}/wp-json/wp/v2/standards-working-groups-tag",
            taxonomy: "standards-working-groups-tag",
          }.freeze,
          "groups" => {
            kind: "Domain Working Group",
            feed: "ogc-rest-dwg",
            page: "#{BASE}/wp-json/wp/v2/groups",
            areas: "ogc-rest-dwg-area",
            areas_page: "#{BASE}/wp-json/wp/v2/groups-tag",
            taxonomy: "groups-tag",
          }.freeze,
        }.freeze

        # The register URIs the parser mints: one per unit from the slug the
        # site gives its page, stable across snapshots; one for the body itself
        # and one for each of its committees, which the register holds as
        # organizations and not as units
        UNITS = "https://relaton.org/units/ogc/%<slug>s"
        ORGANIZATION = "https://relaton.org/orgs/ogc"
        COMMITTEE = "https://relaton.org/orgs/ogc/%<committee>s"

        # The identifier schemes the identifier_schemes scheme gives a unit of
        # this body, and the field of a record that states each
        SLUG = "ogc-slug"
        ABBREVIATION = "ogc-wg-abbrev"
        REST_ID = "ogc-rest-id"

        # The state the procedures give a subgroup that has not elected
        # otherwise, which a record states where no reading states one
        PERSISTENT = "persistent"

        STATED = "stated"
        INFERRED = "inferred"
        STATE_CHANGE = "state-change"
        CONCLUSION = "conclusion"
        CONCLUDED = "concluded"

        # The event a change of state between two snapshots is, where the
        # shared vocabulary names the change
        TRANSITIONS = {
          "active" => { "dormant" => "dormancy",
                        "concluded" => "conclusion" },
          "dormant" => { "active" => "resumption",
                         "concluded" => "conclusion" },
        }.freeze

        class << self
          # A reading takes four feeds: the two registers, and the two
          # vocabularies their records state an area by reference into
          # rubocop:disable Metrics/ParameterLists

          #
          # The unit records of one reading of the registers: those this
          # snapshot states, each with the history its previous record held,
          # then those it drops, concluded from the pair of snapshots
          #
          # @param swgs [String] the register of the Standards Working Groups
          # @param dwgs [String] the register of the Domain Working Groups
          # @param at [String] when the feeds were fetched
          # @param swg_areas [String] the vocabulary a Standards Working Group
          #   states its area by
          # @param dwg_areas [String] the vocabulary a Domain Working Group
          #   states its area by
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot
          # @return [Array<Relaton::Org::Unit>]
          def parse(swgs, dwgs, at:, swg_areas:, dwg_areas:, previous: [])
            snapshot = Snapshot.new(
              swgs, dwgs, at: at, swg_areas: swg_areas, dwg_areas: dwg_areas
            )
            earlier = previous.to_h { |unit| [slug_of(unit), unit] }
            units = stated_of(snapshot, earlier) + dropped_of(earlier, snapshot)
            Parsers::Provenance.stamp(units, at: at, parser: name)
          end
          # rubocop:enable Metrics/ParameterLists

          #
          # Writes the records of a snapshot as the register's files: one YAML
          # file per unit, named by the slug the site gives its page
          #
          # @param units [Array<Relaton::Org::Unit>]
          # @param dir [String] the directory, made where it is absent
          # @return [Array<String>] the paths written
          def write(units, dir)
            FileUtils.mkdir_p(dir)
            units.map do |unit|
              path = File.join(dir, "#{slug_of(unit)}.yaml")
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
              feed = snapshot.reading_of(row).register
              carry(earlier.delete(row["slug"]), unit, feed)
            end
          end

          # The units the site dropped: those of the previous records that this
          # snapshot did not state
          def dropped_of(earlier, snapshot)
            earlier.values.map do |unit|
              conclude(unit, register_of(unit, snapshot))
            end
          end

          # A unit the register already held: its record keeps the statuses the
          # register held, adds the events this reading states that the register
          # did not, and gains the assignment and the event of a state this
          # reading states differently
          def carry(earlier, unit, feed)
            return unit unless earlier

            from = last_status_of(earlier)
            to = last_status_of(unit)
            unit.status = earlier.status + (from == to ? [] : unit.status)
            unit.events = earlier.events + events_added(earlier, unit, feed,
                                                        from, to)
            unit
          end

          def last_status_of(unit)
            unit.status.last&.status
          end

          # The events a reading adds to a unit the register held: those it
          # states that the register did not, and the event of the change of a
          # state where the reading states the change not itself
          def events_added(earlier, unit, feed, from, to)
            stated = newly_stated_of(earlier, unit)
            type = transition_type_of(from, to, unit)
            return stated unless type

            stated + [transition_of(type, unit, earlier, feed)]
          end

          # The events a reading states that the register did not hold: an event
          # is held already where the register holds one of its type and date
          def newly_stated_of(earlier, unit)
            unit.events.reject do |event|
              earlier.events.any? do |held|
                held.type == event.type && held.date == event.date
              end
            end
          end

          # The shared type of the event a change of state between two
          # snapshots is, and nil where the state did not change or the reading
          # states the change itself
          def transition_type_of(from, to, unit)
            return nil if from == to

            type = TRANSITIONS.dig(from, to) || STATE_CHANGE
            type unless unit.events.any? { |event| event.type == type }
          end

          # The event of a change of state the site dates not: it is dated by
          # the assignment that states the state the unit reached where that
          # dates it, and by the snapshot where it does not
          def transition_of(type, unit, earlier, feed)
            from = unit.status.last&.valid&.from
            Unit::Event.new(
              type: type, date: from || feed.at,
              decision: snapshots_of(earlier, feed), certainty: STATED,
              date_certainty: from ? STATED : INFERRED
            )
          end

          # A unit the site dropped: the record the register held, with the
          # status the pair of snapshots infers and the event that concludes it.
          # The site dates no disbandment and decides none, so the event is
          # dated by the snapshot that first missed the unit, and a record that
          # is already concluded is carried as it stands
          def conclude(earlier, feed)
            return earlier if last_status_of(earlier) == CONCLUDED

            Parsers::SnapshotRule.conclude(
              earlier, feed.at,
              assignment: concluded_assignment_of(feed),
              event: conclusion_of(earlier, feed),
              sources: [feed.source]
            )
          end

          # The register a previous record was read from, by the feed it cites:
          # the one whose records it was read among, and where it cites none of
          # them, the first register of the body, because every record of this
          # register cites one of the two
          def register_of(unit, snapshot)
            cited = unit.sources.map(&:feed)
            names = REGISTERS.values.map { |shape| shape[:feed] }
            name = names.find { |feed| cited.include?(feed) } || names.first
            snapshot.feed_of(name)
          end

          # The status the pair of snapshots infers, dated by the later one
          def concluded_assignment_of(feed)
            Unit::StatusAssignment.new(
              status: CONCLUDED,
              valid: Unit::Validity.new(from: feed.at),
              source: feed.source,
              certainty: INFERRED,
            )
          end

          def conclusion_of(earlier, feed)
            Unit::Event.new(
              type: CONCLUSION, date: feed.at,
              decision: snapshots_of(earlier, feed), certainty: INFERRED,
              date_certainty: INFERRED
            )
          end

          # The pair of snapshots an event is read from, stated as the document
          # the register read them in: an event holds no source of its own
          def snapshots_of(earlier, feed)
            Unit::DocumentRef.new(
              ref: feed.page,
              identifier: "previous sha256:#{digest_of(earlier, feed)}; " \
                          "current sha256:#{feed.sha256}",
            )
          end

          # The digest of the snapshot a previous record was last read from,
          # where the record states one
          def digest_of(unit, feed)
            cited = unit.sources.reverse.find do |source|
              source.feed == feed.feed
            end
            cited&.sha256
          end

          # The slug the site gives a unit's page, read from the record's own
          # identifier
          def slug_of(unit)
            unit.identifiers
              .find { |identifier| identifier.scheme == SLUG }
              .notation
          end
        end
      end
    end
  end
end
