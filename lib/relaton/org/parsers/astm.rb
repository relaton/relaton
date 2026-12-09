# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the register of technical committees ASTM International publishes
      # on its site into unit records: one per committee and one per
      # subcommittee. The site states the committees on a listing
      # page, each committee's formation and the pages of its facts on its own
      # page, its scope on a page of its own, its subcommittees on a listing
      # page of its own and each subcommittee on a page of its own, so a
      # reading is one page per fact and the record carries each fact with the
      # page it was read from. The site states no status, no end and no date of
      # a change, so the record dates nothing the site dates not.
      #
      # The pages the site links to are followed as the pages state them and
      # never built, and the officers pages the committee pages link to are
      # never read: a post is held by a person the register names nowhere.
      #
      #   units = Relaton::Org::Parsers::Astm.parse(pages, at: "2026-12-09")
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Astm.write(units, "register")
      class Astm
        autoload :Snapshot, "relaton/org/parsers/astm/snapshot"
        autoload :Record, "relaton/org/parsers/astm/record"

        SCHEME = "astm"

        # The pages a reading is read from, as a record names them and where
        # they are published: the listing of the committees, and the page of
        # one committee, the page of its scope, the listing of its
        # subcommittees and the page of one subcommittee
        FEED = "astm-committee-listing"
        FEED_URL = "https://www.astm.org/membership-participation/" \
                   "technical-committees/committee-all"
        PAGE = "astm-committee-page"
        SCOPE = "astm-committee-scope"
        SUBCOMMITTEES = "astm-subcommittee-listing"
        SUBCOMMITTEE = "astm-subcommittee-page"

        # The scheme the identifier_schemes scheme gives a unit, and the
        # register URIs the parser mints: one per unit from the designation
        # ASTM gives it, lowercased, stable across snapshots
        DESIGNATION_SCHEME = "astm-designation"
        UNITS = "https://relaton.org/units/astm/%<slug>s"

        # One page of the site, as a run fetched it
        Page = Struct.new(:url, :content, keyword_init: true)

        # The words the site states the kinds of its units by, as the kinds
        # scheme holds the ASTM term for each: a committee is one of the
        # technical committees the site publishes, and the subcommittees are
        # the units the site states under one
        TERMS = { committee: "Technical Committee",
                  subcommittee: "Subcommittee" }.freeze

        STATED = "stated"
        INFERRED = "inferred"
        ACTIVE = "active"
        FORMATION = "formation"
        CONCLUDED = "concluded"
        CONCLUSION = "conclusion"

        class << self
          #
          # The unit records of one reading of the pages: those the pages
          # state, each with the history its previous record held, then those
          # the listing drops, concluded from the pair of snapshots. A reading
          # that read no listing states no conclusion: pages a bounded reading
          # did not visit are not pages the site dropped
          #
          # @param pages [Array<Relaton::Org::Parsers::Astm::Page>] the pages
          #   of the reading, in the order they were read
          # @param at [String] when the pages were fetched
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot
          # @return [Array<Relaton::Org::Unit>]
          def parse(pages, at:, previous: [])
            snapshot = Snapshot.new(pages, at: at)
            earlier = previous.to_h { |unit| [slug_of(unit), unit] }
            units = stated_of(snapshot, earlier)
            units += dropped_of(earlier, snapshot) if snapshot.listing
            Parsers::Provenance.stamp(units, at: at, parser: name)
          end

          #
          # Writes the records of a snapshot as the register's files: one YAML
          # file per unit, named by the designation ASTM gives it, lowercased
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

          # The crawl plan of a reading, in the links the pages state: the
          # committee pages a listing links to, the pages of the scope and of
          # the subcommittees a committee page links to, and the subcommittee
          # pages a subcommittee listing links to. The officers pages a
          # committee page links to are never followed
          def committee_pages_in(listing)
            Snapshot.committee_pages_in(listing)
          end

          def links_in(committee_page)
            Snapshot.links_in(committee_page)
          end

          def jurisdiction_pages_in(subcommittee_listing)
            Snapshot.jurisdiction_pages_in(subcommittee_listing)
          end

          private

          # The units the pages state, each carrying what the register already
          # held of it; a unit stated here leaves the previous records
          def stated_of(snapshot, earlier)
            snapshot.rows.values.map do |row|
              unit = Record.new(row, snapshot: snapshot).unit
              carry(earlier.delete(row["slug"]), unit)
            end
          end

          # The units the listing dropped: those of the previous records that
          # the listing does not state
          def dropped_of(earlier, snapshot)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # A unit the register already held: its record keeps the statuses and
          # the events the register had. The site states the status a unit
          # stands in by listing it and dates none, so a status this reading
          # states differently needs no event of its own and none is inferred,
          # and the formation the reading states again is the one the register
          # already holds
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

          # A unit the listing dropped: the record the register held, with the
          # status the pair of snapshots infers and the event that concludes
          # it. The site dates no removal from the listing, so the event is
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

          # The pair of snapshots an inferred event is read from, stated as the
          # document the listing read them in: an event holds no source of its
          # own
          def snapshots_of(earlier, snapshot)
            Unit::DocumentRef.new(
              ref: FEED_URL,
              identifier: "previous sha256:#{digest_of(earlier)}; " \
                          "current sha256:#{snapshot.sha256}",
            )
          end

          # The digest of the listing a previous record was last read from,
          # where the record states one
          def digest_of(unit)
            unit.sources.reverse.find { |source| source.feed == FEED }&.sha256
          end

          # The slug a record was read under, read from its own identifier
          def slug_of(unit)
            File.basename(unit.id)
          end
        end
      end
    end
  end
end
