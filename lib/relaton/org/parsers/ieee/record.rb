# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class Ieee
        # One unit of the reading as a unit record: the name the page states
        # it by, the short form the body gives it where it states one, the
        # kind the site states the unit by, the unit its page states it a
        # unit of, and the status the page that lists it states it in, with
        # the page each fact was read from. The site states no status and
        # dates no change: the listings are the site's account of the units
        # that stand, and the reading dates the reading.
        class Record
          #
          # @param row [Hash] one unit row of the reading
          # @param snapshot [Relaton::Org::Parsers::Ieee::Snapshot] the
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
              id: id, sdo: Unit::Agent.new(**Ieee::SDO), kind: kind,
              identifiers: identifiers, names: names, status: status,
              parents: parents, sources: sources
            )
          end

          private

          attr_reader :row, :snapshot

          #
          # The register URI of the unit, from the slug the reading minted it
          # from
          #
          # @return [String]
          def id
            format(Ieee::UNITS, slug: row["slug"])
          end

          def kind
            Unit::Kind.new(
              scheme: Ieee::SCHEME,
              concept: row["kind"],
              shared: shared_of(:kinds, row["kind"]),
              duration: Schemes.duration_of_term(Ieee::SCHEME, row["kind"]),
              source: source_of(row["kind_page"]),
            )
          end

          # The identifiers the reading states: the short form the body gives
          # the unit where it states one, and the designation the listing
          # states a working group of the 802 committee by
          def identifiers
            row["identifiers"].map do |identifier|
              Unit::Identifier.new(
                scheme: identifier["scheme"],
                notation: identifier["notation"],
                source: source_of(row["identifier_page"]),
              )
            end
          end

          # The site states one name of a unit, in English
          def names
            row["names"].map do |name|
              Unit::Name.new(language: "en", text: name["text"],
                             source: source_of(row["name_page"]))
            end
          end

          # The listings are the site's account of the units that stand, and
          # they date none of them: the status is stated by the page that
          # states the unit
          def status
            [Unit::StatusAssignment.new(
              status: Ieee::ACTIVE,
              source: source_of(row["status_page"]),
              certainty: Ieee::STATED,
            )]
          end

          # The parent the page states: the Board a standing committee is a
          # committee of, the body the page of the Board states it was
          # established and appointed by, and the 802 committee the listing
          # states its groups under
          def parents
            return [] unless row["parent"]

            [parentage_of(row["parent"])]
          end

          # A parentage the page states: of a unit where it states the unit
          # the record is a unit of, and of an organization where it states
          # the organization that established it
          def parentage_of(parent)
            parentage = if parent["unit"]
                          Unit::Parentage.new(unit: unit_ref_of(parent))
                        else
                          Unit::Parentage.new(
                            organization: organization_of(parent),
                          )
                        end
            parentage.source = source_of(row["parent_page"])
            parentage
          end

          def unit_ref_of(parent)
            Unit::UnitRef.new(
              ref: format(Ieee::UNITS, slug: parent["unit"]),
            )
          end

          def organization_of(parent)
            Unit::Agent.new(
              **parent["organization"].transform_keys(&:to_sym),
            )
          end

          # The pages a record was read from, in the order the reading read
          # them
          def sources
            row["pages"].map { |page| source_of(page) }
          end

          def source_of(page)
            @snapshot.source_of(page)
          end

          # The shared value a scheme gives a value the site states, and the
          # value itself where no scheme knows it, so the record carries what
          # the site stated and #diagnostics reports it
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, Ieee::SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end
        end
      end
    end
  end
end
