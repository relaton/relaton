# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class Itu
        # One unit of a reading as a unit record. The pages state a unit's
        # facts per
        # study period, so every assignment carries the period that states it,
        # and a
        # page that dates a fact dates it at the precision it states: a year, a
        # month or a full date. What no page states, the record states not.
        class Record
          ENGLISH = "en"

          #
          # @param row [Relaton::Org::Parsers::Itu::Snapshot::Row] the unit as
          # the
          #   reading stated it
          # @param snapshot [Relaton::Org::Parsers::Itu::Snapshot] the reading
          # the
          #   record was read from
          def initialize(row, snapshot:)
            @row = row
            @snapshot = snapshot
          end

          #
          # The record as a unit record
          #
          # @return [Relaton::Org::Unit]
          def unit
            Unit.new(
              id: id, sdo: Unit::Agent.new(**SDO), kind: kind,
              identifiers: identifiers, names: names,
              abbreviations: abbreviations, status: status, parents: parents,
              posts: posts, scope: scopes, events: events, sources: row.sources
            )
          end

          private

          attr_reader :row, :snapshot

          #
          # The register URI of the unit, from the acronym its page states and
          # in
          # the register of its sector
          #
          # @return [String]
          def id
            format(UNITS, sector: snapshot.sector, slug: row.slug)
          end

          # The kind of the unit in the words its page states and in the shared
          # scheme, for as long as that kind of unit stands
          def kind
            shared = shared_of(:kinds, row.kind)
            Unit::Kind.new(
              scheme: SCHEME, concept: row.kind, shared: shared,
              duration: Schemes.duration_of_term(SCHEME, row.kind)
            )
          end

          # One identifier per designation the pages state, each kept whole as
          # its
          # page writes it, with the scheme the identifier_schemes scheme gives
          # the
          # register for the word the page states the kind by
          def identifiers
            row.designations.map do |designation|
              Unit::Identifier.new(
                scheme: scheme_of(designation[:key]),
                notation: designation[:notation],
                canonical: identifier_scheme(designation[:key])["canonical"],
                source: designation[:source],
              )
            end
          end

          # The names of a unit in the order the periods stated them
          def names
            by_period(row.names).map do |entry|
              Unit::Name.new(language: ENGLISH, text: entry[:text],
                             valid: validity_of_period(entry[:period]),
                             source: entry[:source])
            end
          end

          # The acronyms the pages state, kept as the abbreviations of the unit
          def abbreviations
            row.designations.filter_map do |designation|
              next unless designation[:acronym]

              Unit::Name.new(language: ENGLISH, text: designation[:notation])
            end
          end

          # The assignments of a status in the order they happened, and the
          # ones a
          # page dates not after them, each with where it was read
          def status
            by_period(row.statuses).map do |entry|
              Unit::StatusAssignment.new(
                status: entry[:status], period: entry[:period],
                valid: validity_of(entry[:valid]), source: entry[:source],
                certainty: entry[:certainty]
              )
            end
          end

          # The units a unit is under, by the register URI of each, and the
          # sector
          # of the register where the unit is a study group
          def parents
            row.parents.map do |entry|
              Unit::Parentage.new(**parentage_of(entry[:slug]),
                                  source: entry[:source])
            end
          end

          def parentage_of(slug)
            return { organization: sector_agent } if slug == SECTOR

            ref = format(UNITS, sector: snapshot.sector, slug: slug)
            { unit: Unit::UnitRef.new(ref: ref) }
          end

          def sector_agent
            sector = SECTORS.fetch(snapshot.sector)
            Unit::Agent.new(ref: sector[:organization],
                            abbreviation: sector[:abbreviation],
                            name: sector[:name])
          end

          # The posts the management lists state, with the shared role the
          # member_roles scheme gives the title the page prints and the period
          # the
          # list states them for
          def posts
            row.posts.map do |entry|
              Unit::Post.new(
                role: shared_of(:member_roles, entry[:title]),
                holder: entry[:holder], period: entry[:period],
                term: validity_of_period(entry[:period]),
                source: entry[:source]
              )
            end
          end

          def scopes
            row.scopes.map do |entry|
              Unit::Scope.new(
                language: ENGLISH, text: entry[:text], period: entry[:period],
                valid: validity_of_period(entry[:period]),
                source: entry[:source]
              )
            end
          end

          # The events the pages state: a merger, with the body that decided it
          # and
          # the units it merged and the unit it formed, and the change of state
          # of a
          # unit a terminated or a disbanded list names, which the page dates
          # or
          # does not
          def events
            row.events.map do |entry|
              Unit::Event.new(
                type: shared_of(:event_types, entry[:type]), date: entry[:date],
                decided_by: decided_by_of(entry),
                predecessors: references_of(entry[:predecessors]),
                successors: references_of(entry[:successors]),
                certainty: entry[:certainty],
                date_certainty: entry[:date] ? STATED : nil,
                source: entry[:source]
              )
            end
          end

          # The body that decided a merger, in the words the page names it by
          def decided_by_of(entry)
            return nil unless entry[:decided_by]

            Unit::Agent.new(abbreviation: entry[:decided_by])
          end

          # The study groups a merger merged and the study group it formed, by
          # the
          # register URI and the acronym of each
          def references_of(slugs)
            slugs.to_a.map do |slug|
              Unit::UnitRef.new(
                ref: format(UNITS, sector: snapshot.sector, slug: slug),
                scheme: scheme_of(STUDY_GROUP_LETTERS),
                notation: acronym_of(slug),
              )
            end
          end

          # The acronym the record of a study group states, where the reading
          # stated
          # one, so that a merger names its study groups as the pages name them
          def acronym_of(slug)
            designation = snapshot.rows.find { |stated| stated.slug == slug }
              &.designations&.find { |stated| stated[:acronym] }
            designation && designation[:notation]
          end

          # The identifier scheme of a designation, which the reading keyed by
          # the
          # word its page states the kind with; nil where no scheme holds that
          # word
          def scheme_of(key)
            IDENTIFIER_SCHEMES.dig(snapshot.sector, key)
          end

          def identifier_scheme(key)
            name = scheme_of(key)
            Schemes.identifier_schemes(SCHEME).find do |entry|
              entry["scheme"] == name
            end || {}
          end

          # The facts of a unit in the order the periods stated them: by the
          # date
          # each holds from, and the ones no page dates last. Facts the same
          # date holds keep the order the pages stated them in, for a sort of
          # equal keys is not stable and Ruby leaves its order open
          def by_period(facts)
            facts.each_with_index
              .sort_by { |entry, index| [position_of(entry), index] }
              .map(&:first)
          end

          # The position of a fact in the life of a unit, from the date a page
          # states for it or from the years of the period that states it
          def position_of(entry)
            from = entry[:valid] && entry[:valid][:from]
            return [0, from] if from

            years = entry[:period].to_s.scan(YEARS)
            years.length == 2 ? [0, years.first] : [1, ""]
          end

          # The interval a period states, from its years
          def validity_of_period(period)
            years = period.to_s.scan(YEARS)
            return nil unless years.length == 2

            Unit::Validity.new(from: years.first, to: years.last)
          end

          # The interval a page states, at the precision it states it
          def validity_of(valid)
            return nil unless valid.is_a?(Hash)

            Unit::Validity.new(from: valid[:from], to: valid[:to])
          end

          # The shared value a scheme gives a value of the pages, and the value
          # itself where no scheme knows it, so the record carries what the
          # page
          # stated and #diagnostics reports it
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end
        end
      end
    end
  end
end
