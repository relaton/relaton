# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class Astm
        # One committee or subcommittee as a unit record: the designation
        # ASTM gives it, the name a page states, the kind the site states the
        # unit by, the unit its designation makes it a unit of, the scope the
        # scope page states and the year the committee page states it was
        # formed in, with the page each fact was read from.
        #
        # The site states no status and dates no change: the listing is the
        # site's account of the units that stand, and the snapshot dates the
        # reading. A subcommittee is a unit of the committee its designation
        # names, and of the subcommittee between them where the designation
        # names three levels: the designation carries the parentage the site
        # prints, and the record reads it from there.
        class Record
          # The body the register is the register of, by its site
          SDO = { ref: "https://www.astm.org",
                  name: "ASTM International" }.freeze

          #
          # @param row [Hash] one unit of the reading
          # @param snapshot [Relaton::Org::Parsers::Astm::Snapshot] the reading
          #   the record was read from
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
              identifiers: identifiers, names: names, status: status,
              parents: parents, scope: scope, events: events,
              sources: row["sources"]
            )
          end

          private

          attr_reader :row, :snapshot

          #
          # The register URI of the unit, from the designation ASTM gives it,
          # lowercased
          #
          # @return [String]
          def id
            format(UNITS, slug: row["slug"])
          end

          def kind
            Unit::Kind.new(
              scheme: SCHEME,
              concept: concept,
              shared: shared_of(:kinds, concept),
              duration: Schemes.duration_of_term(SCHEME, concept),
            )
          end

          # The ASTM term for the kind of a unit, which the site states and the
          # reading holds as the kinds scheme holds it
          def concept
            row["kind"]
          end

          def identifiers
            [Unit::Identifier.new(
              scheme: DESIGNATION_SCHEME,
              notation: row["designation"],
              canonical: identifier_scheme["canonical"],
            )]
          end

          def identifier_scheme
            Schemes.identifier_schemes(SCHEME)
              .find { |entry| entry["scheme"] == DESIGNATION_SCHEME }
          end

          # The site states one name of a unit, in English
          def names
            name = row["name"]
            return [] if name.nil? || name.empty?

            [Unit::Name.new(language: "en", text: name)]
          end

          # The listing is the site's account of the units that stand, and it
          # dates none of them: the status is stated by the first page that
          # stated the unit
          def status
            [Unit::StatusAssignment.new(
              status: ACTIVE, source: row["sources"].first, certainty: STATED,
            )]
          end

          # The unit the designation makes this one a unit of: a subcommittee
          # of a committee, and a subcommittee of a subcommittee where the
          # designation names three levels
          def parents
            parent = designation.split(".")[0...-1]
            return [] if parent.empty?

            [Unit::Parentage.new(
              unit: Unit::UnitRef.new(
                ref: format(UNITS, slug: parent.join(".").downcase),
              ),
            )]
          end

          def designation
            row["designation"]
          end

          def scope
            text = row["scope"]
            return [] if text.nil? || text.empty?

            [Unit::Scope.new(language: "en", text: text,
                             source: source_of(SCOPE))]
          end

          # The year the committee page states the unit was formed in, where it
          # states one
          def events
            year = row["formed"]
            return [] unless year

            [Unit::Event.new(
              type: FORMATION, date: year,
              certainty: STATED, date_certainty: STATED,
              source: source_of(PAGE)
            )]
          end

          # The source of the page of the class a fact was read from, where the
          # reading read one
          def source_of(feed)
            row["sources"].find { |source| source.feed == feed }
          end

          # The shared value a scheme gives a value the site states
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end
        end
      end
    end
  end
end
