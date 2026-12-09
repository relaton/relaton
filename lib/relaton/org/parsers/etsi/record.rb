# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class Etsi
        # One row of the registers as a unit record. The selector states the
        # facts of a body as they stand at the snapshot and dates none of
        # them; the closed register dates the closure it states, and states
        # the note the closure was recorded in whole, as the only account of
        # the decision the register holds.
        class Record
          # The body every unit of the registers is a unit of, by its site
          SDO = { ref: "https://www.etsi.org", name: "ETSI" }.freeze

          # The selector's word for the register a closed row states a body
          # ended in, which the status scheme holds its concluded by
          CLOSED = "Closed"

          #
          # @param row [Hash] one row of the reading
          # @param snapshot [Relaton::Org::Parsers::Etsi::Snapshot] the
          #   reading the record was read from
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
              parents: parents, events: events,
              sources: snapshot.sources_of(row)
            )
          end

          private

          attr_reader :row, :snapshot

          # Whether the row was read from the selector
          def listing?
            row["origin"] == "listing"
          end

          #
          # The register URI of the unit, from the number the portal gives a
          # body of the selector and the designation the closed register
          # states for a body it holds
          #
          # @return [String]
          def id
            format(Etsi::UNITS, key: row["key"])
          end

          def kind
            Unit::Kind.new(
              scheme: Etsi::SCHEME, concept: kind_term,
              shared: shared_of(:kinds, kind_term),
              duration: Schemes.duration_of_term(Etsi::SCHEME, kind_term),
              source: kind_source
            )
          end

          # The word the pages state the kind of the unit by: the expansion a
          # group card of the public listing states where one states it; the
          # type a row of the closed register states; the class of the
          # selector where the selector states a technical body or an
          # open-source group the listing states no card for; and the name the
          # selector states, which carries the kind of the governance, the
          # external and the special bodies in its own words
          def kind_term
            return row["kind"] if row["kind"]
            return row["type"] unless listing?

            case row["class"]
            when "ISG" then "ISG"
            when "TB", "OSM" then row["class"]
            else row["name"]
            end
          end

          # The page the kind was read from: the public listing where its
          # card stated one, and the row's own page where it did not
          def kind_source
            row["kind-source"] || row["source"]
          end

          def identifiers
            if listing?
              [identifier(Etsi::TBID, row["tbid"]),
               identifier(Etsi::ACRONYM, row["acronym"])]
            elsif row["parent-tbid"].nil?
              [identifier(Etsi::ACRONYM, row["group"])]
            else
              []
            end
          end

          # A row of the closed register that states a group of a body states
          # the body's acronym in its group, which is the parent's and not
          # the group's own, so the record states no identifier of its own
          def identifier(scheme, notation)
            Unit::Identifier.new(
              scheme: scheme,
              notation: notation.to_s,
              canonical: identifier_scheme(scheme)["canonical"],
              source: row["source"],
            )
          end

          def identifier_scheme(name)
            Schemes.identifier_schemes(Etsi::SCHEME)
              .find { |entry| entry["scheme"] == name }
          end

          # The pages state one name of a unit, in English
          def names
            return [] if row["name"].to_s.empty?

            [Unit::Name.new(language: "en", text: row["name"],
                            source: row["source"])]
          end

          def status
            if listing?
              [Unit::StatusAssignment.new(
                status: Etsi::ACTIVE, source: row["source"],
                certainty: Etsi::STATED
              )]
            else
              [Unit::StatusAssignment.new(
                status: shared_of(:status, CLOSED),
                valid: closing.empty? ? nil : Unit::Validity.new(from: closing),
                source: row["source"], certainty: Etsi::STATED
              )]
            end
          end

          # The date the closed register dates a closure by
          def closing
            row["closing"].to_s
          end

          # The parent of a unit the closed register states a group of: the
          # body its group names, which the selector holds
          def parents
            return [] unless row["parent-tbid"]

            [Unit::Parentage.new(
              unit: Unit::UnitRef.new(
                ref: format(Etsi::UNITS, key: row["parent-tbid"]),
                scheme: Etsi::ACRONYM, notation: row["group"]
              ),
              source: row["source"],
            )]
          end

          # The closure a row of the closed register states: a replacement
          # where its note names a successor, and a conclusion where it does
          # not
          def events
            return [] if listing?

            [Unit::Event.new(
              type: row["successors"].any? ? Etsi::REPLACEMENT : Etsi::CONCLUSION,
              date: closing.empty? ? nil : closing,
              decision: decision,
              successors: successors,
              certainty: Etsi::STATED,
              date_certainty: closing.empty? ? nil : Etsi::STATED,
              source: row["source"],
            )]
          end

          # The decision the event cites: the note itself, whole, as the only
          # account of the decision the register holds
          def decision
            return nil unless noted?

            Unit::DocumentRef.new(identifier: row["note"])
          end

          # Whether the register states a note: it leaves the cell of a row
          # it holds none for blank
          def noted?
            row["note"].to_s.match?(/[[:alnum:]]/)
          end

          # The units the note states a successor by, as the number the
          # portal addresses each by
          def successors
            row["successors"].map do |tbid|
              Unit::UnitRef.new(scheme: Etsi::TBID, notation: tbid)
            end
          end

          # The shared value a scheme gives a value of the pages, and the
          # value itself where no scheme knows it, so the record carries what
          # the pages stated and #diagnostics reports it
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, Etsi::SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end
        end
      end
    end
  end
end
