# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class Un
        # One unit of a reading as a unit record. The pages state a unit's
        # facts as they stand and date only what they date: the founding of
        # the Organization, the resolution that established a subsidiary
        # organ, and the dates a note states. Every fact a record states
        # carries the page it was read from, and no fact carries an interval
        # the pages date not.
        class Record
          ENGLISH = "en"

          #
          # @param row [Relaton::Org::Parsers::Un::Snapshot::Row] the unit as
          #   the reading stated it
          # @param snapshot [Relaton::Org::Parsers::Un::Snapshot] the reading
          #   the unit was read from
          def initialize(row, snapshot:)
            @row = row
            @snapshot = snapshot
          end

          #
          # The unit as a unit record
          #
          # @return [Relaton::Org::Unit]
          def unit
            Unit.new(
              id: id, sdo: Unit::Agent.new(**Un::SDO), kind: kind,
              identifiers: identifiers, names: names,
              status: statuses, parents: parents, events: events,
              charter: charter, sources: row.sources
            )
          end

          private

          attr_reader :row, :snapshot

          #
          # The register URI of the unit, from the slug the reading gave it
          #
          # @return [String]
          def id
            format(Un::UNITS, slug: row.slug)
          end

          # The kind of the unit in the word its page states it by, and in the
          # shared scheme, for as long as that kind of unit stands. A word the
          # scheme holds no row for is stated as the page states it and the
          # record reports it
          def kind
            Unit::Kind.new(
              scheme: Un::SCHEME, concept: row.kind, shared: shared_kind,
              duration: row.kind && Schemes.duration_of_term(Un::SCHEME,
                                                             row.kind)
            )
          end

          # The shared concept the kinds scheme maps the word a page states a
          # unit's kind by, where it maps it
          def shared_kind
            return nil if row.kind.nil?

            shared = Schemes.resolve(:kinds, Un::SCHEME, row.kind)
            shared.is_a?(Schemes::Diagnostic) ? nil : shared
          end

          # One identifier per designation the pages state, kept whole as its
          # page or the UN's own designations write it
          def identifiers
            return [] if row.designation.nil?

            [Unit::Identifier.new(
              scheme: row.scheme, notation: row.designation,
              canonical: row.canonical
            )]
          end

          # The name the page states, in the language the pages are written in
          def names
            [Unit::Name.new(language: ENGLISH, text: row.name)]
          end

          # The status the page states the unit holds, with where it was read
          def statuses
            row.status.map do |entry|
              Unit::StatusAssignment.new(
                status: entry[:status], certainty: STATED,
                source: entry[:source]
              )
            end
          end

          # The units a unit is under, by the register URI of each, and the
          # organization the page names where it names no unit of the reading
          def parents
            row.parents.map { |entry| parentage_of(entry) }
          end

          # One parentage of a unit: the unit the reading states it under, or
          # the organization the page names where it names no unit of the
          # reading
          def parentage_of(entry)
            return unit_parentage_of(entry) unless entry[:organization]

            Unit::Parentage.new(organization: entry[:organization],
                                source: entry[:source])
          end

          # The parentage of a unit the reading states another unit under
          def unit_parentage_of(entry)
            Unit::Parentage.new(
              unit: Unit::UnitRef.new(
                ref: format(Un::UNITS, slug: entry[:slug]),
              ),
              source: entry[:source],
            )
          end

          # The charter a unit works under, where the page states one
          def charter
            return nil if row.charter.nil?

            Unit::Charter.new(document: row.charter[:document],
                              source: row.charter[:source])
          end

          # The events the pages state: what established a unit, what changed
          # its designation or replaced it, each with the date the page states
          # and the document it names, where it names either
          def events
            row.events.map do |entry|
              Unit::Event.new(
                type: shared_event_type(entry[:type]),
                date: entry[:date],
                certainty: entry[:certainty],
                decision: entry[:decision],
                predecessors: entry[:predecessors] || [],
                date_certainty: entry[:date] ? STATED : nil,
              )
            end
          end

          # The shared value the event_types scheme gives the kind of event a
          # page states, and the kind itself where the scheme holds no row for
          # it, so the record carries what the page stated and #diagnostics
          # reports it
          def shared_event_type(type)
            resolved = Schemes.resolve(:event_types, Un::SCHEME, type)
            resolved.is_a?(Schemes::Diagnostic) ? type : resolved
          end
        end
      end
    end
  end
end
