# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads ETSI's registers of technical bodies into unit records: the
      # bodies the portal's selector lists, each with the number the portal
      # addresses it by, the acronym its link prints, the name its link states
      # and the kind the selector's class states or the public listing's group
      # card states; and the bodies the closed register states, each with the
      # status and the closing date its row states, the note the closure was
      # recorded in and the successor the note's statements of a transfer or a
      # creation name.
      #
      # The selector states no kind in words: it classes its rows as technical
      # bodies, industry specification groups, open-source groups and the
      # governance, external and special entries beside them, so a body whose
      # class the kinds scheme cannot read a kind from takes its kind from the
      # group card the public listing states for it, and a body the listing
      # states no card for takes the word its class or its name states. The
      # closed register types its rows by the abbreviations of the kinds
      # vocabulary, some of which it states nowhere in full, so a type the
      # kinds scheme holds is read and a type it does not hold is carried as
      # the register states it and reported on the record.
      #
      # The closed register states no number for the bodies it holds, and the
      # selector states no parent for the bodies it lists: both are top-level
      # bodies of ETSI. A closed row whose group names a body the selector
      # lists and whose type names a group of one is the closure of that
      # group, and its record states the body it names as its parent.
      #
      #   units = Relaton::Org::Parsers::Etsi.parse(File.read("tb.aspx"),
      #                                             closed: File.read("closed"),
      #                                             groups: [listing_1,
      #                                                      listing_2],
      #                                             at: "2026-12-09",
      #                                             previous: register)
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Etsi.write(units, "register")
      #
      # A unit the register drops is concluded from the pair of snapshots, and
      # a unit whose status changed between them gains the assignment, because
      # the pages state a closure only on the closed register and state no
      # removal from the selector:
      #
      # The register URI of a unit is minted from what its page addresses it
      # by: the portal's number for a body the selector lists, and a slug of
      # the designation its row states for a body the closed register states.
      # A body that moves from the selector to the closed register changes its
      # URI with its register, so a register built on a directory an earlier
      # run wrote keeps the file of the URI the body answered to before.
      class Etsi
        autoload :Snapshot, "relaton/org/parsers/etsi/snapshot"
        autoload :Record, "relaton/org/parsers/etsi/record"

        SCHEME = "etsi"

        # The pages a reading reads, as a record names each and where each is
        # published: the selector the portal lists its bodies by, the closed
        # register, and the public listing whose pages state a group card per
        # body. The listing states its cards by an AJAX result, one page of
        # which names the next by the page it asks for
        FEED = "etsi-tb-selector"
        FEED_URL = "https://portal.etsi.org/tb.aspx"
        CLOSED = "etsi-closed-tbs"
        CLOSED_URL = "https://portal.etsi.org/Services/Closed-TBs"
        GROUPS = "etsi-technical-groups"
        GROUPS_URL = "https://www.etsi.org/technical-groups/"
        GROUPS_DATA_URL =
          "https://www.etsi.org/?sfid=3066&sf_action=get_data" \
          "&sf_data=all&sf_paged=%<page>s"

        # The schemes the identifier_schemes scheme gives a body: the number
        # the portal addresses a body by, the acronym its link prints, and the
        # designation a note writes a body a transfer names by
        TBID = "etsi-tbid"
        ACRONYM = "etsi-tb-acronym"

        # The register URIs the parser mints: one per unit from the number the
        # portal gives it or the designation the closed register states, and
        # one for the body itself, which the pages hold no record of
        UNITS = "https://relaton.org/units/etsi/%<key>s"

        STATED = "stated"
        INFERRED = "inferred"
        ACTIVE = "active"
        CONCLUDED = "concluded"
        CONCLUSION = "conclusion"
        REPLACEMENT = "replacement"

        class << self
          # A reading takes three feeds where the ISO reader takes one: the
          # selector, the closed register, and the pages of the public listing
          # whose group cards state the kind of the bodies both registers hold
          #
          # @param listing [String] the selector's page
          # @param closed [String] the closed register's page
          # @param groups [Array<String>] the pages of the public listing's
          #   AJAX result, in the order the listing states them
          # @param at [String] when the pages were fetched
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot
          # @return [Array<Relaton::Org::Unit>]
          def parse(listing, closed:, at:, groups: [], previous: [])
            snapshot = Snapshot.new(listing, closed: closed,
                                             groups: groups, at: at)
            earlier = previous.to_h { |unit| [key_of(unit), unit] }
            units = stated_of(snapshot, earlier) + dropped_of(earlier,
                                                              snapshot)
            Parsers::Provenance.stamp(link(units), at: at, parser: name)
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

          # The key a unit answers to across snapshots: its acronym and the
          # kind its record states, for the bodies both registers hold an
          # acronym and a kind of — ISG SAI and TC SAI both answer to SAI, and
          # only the kind tells them apart — and its register URI for a unit
          # the closed register states no acronym of
          def key_of(unit)
            acronym = unit.identifiers.find do |identifier|
              identifier.scheme == ACRONYM
            end&.notation
            acronym && unit.kind ? "#{acronym}|#{unit.kind.shared}" : unit.id
          end

          # The units the pages state, each carrying what the register already
          # held of it; a unit stated here leaves the previous records
          def stated_of(snapshot, earlier)
            snapshot.rows.values.map do |row|
              unit = Record.new(row, snapshot: snapshot).unit
              carry(earlier.delete(key_of(unit)), unit)
            end
          end

          # The units the register dropped: those of the previous records that
          # this snapshot did not state
          def dropped_of(earlier, snapshot)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # A unit the register already held: its record keeps the statuses it
          # had, gains the assignment of a status this snapshot states
          # differently, and keeps every event once. The pages state a closure
          # on the closed register itself, so a status this snapshot states
          # differently needs no event of its own and none is inferred
          def carry(earlier, unit)
            return unit unless earlier

            from = last_status_of(earlier)
            to = last_status_of(unit)
            unit.status = earlier.status + (from == to ? [] : unit.status)
            unit.events = carried_events_of(earlier, unit)
            unit
          end

          def last_status_of(unit)
            unit.status.last&.status
          end

          # The events of the previous record and the ones this snapshot
          # states, each once: the closed register states a closure at every
          # reading, and a record keeps the events of the readings before it
          def carried_events_of(earlier, unit)
            (earlier.events + unit.events).uniq do |event|
              [event.type, event.date, event.certainty,
               event.decision&.identifier, event.successors.map(&:notation)]
            end
          end

          # A unit the register dropped: the record the register held, with
          # the status the pair of snapshots infers and the event that
          # concludes it. The register dates no removal from the selector, so
          # the event is dated by the snapshot that first missed the unit, and
          # a record that is already concluded is carried as it stands
          def conclude(earlier, snapshot)
            return earlier if last_status_of(earlier) == CONCLUDED

            Parsers::SnapshotRule.conclude(
              earlier, snapshot.at,
              assignment: concluded_assignment_of(snapshot),
              event: conclusion_of(earlier, snapshot),
              sources: [snapshot.listing_source]
            )
          end

          # The status the pair of snapshots infers, dated by the later one
          def concluded_assignment_of(snapshot)
            Unit::StatusAssignment.new(
              status: CONCLUDED,
              valid: Unit::Validity.new(from: snapshot.at),
              source: snapshot.listing_source,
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

          # The pair of snapshots an inferred event is read from, stated as
          # the document the register read them in: an event holds no source
          # of its own
          def snapshots_of(earlier, snapshot)
            Unit::DocumentRef.new(
              ref: FEED_URL,
              identifier: "previous sha256:#{digest_of(earlier)}; " \
                          "current sha256:#{snapshot.listing_sha256}",
            )
          end

          # The digest of the selector a previous record was last read from,
          # where the record states one
          def digest_of(unit)
            unit.sources.reverse.find do |source|
              source.feed == FEED
            end&.sha256
          end

          # The successor edges the closed register's notes state, resolved
          # where the reading holds the unit they name: the edge names the
          # record's register URI, and an edge whose unit the register holds
          # no record of is left as the note states it, by the number the
          # portal addresses it by
          def link(units)
            held = held_by_tbid(units)
            units.each do |unit|
              unit.events = unit.events.map { |event| linked(event, held) }
            end
            units
          end

          # The units of the reading by the number the portal addresses each
          # by, where it states one
          def held_by_tbid(units)
            units.each_with_object({}) do |unit, held|
              identifier = unit.identifiers.find do |candidate|
                candidate.scheme == TBID
              end
              held[identifier.notation] = unit if identifier
            end
          end

          def linked(event, held)
            return event if event.successors.empty?

            event.successors = event.successors.map do |successor|
              target = held[successor.notation]
              successor_of(successor, target)
            end
            event
          end

          def successor_of(successor, target)
            return successor unless target

            Unit::UnitRef.new(
              ref: target.id,
              scheme: successor.scheme,
              notation: successor.notation,
            )
          end
        end
      end
    end
  end
end
