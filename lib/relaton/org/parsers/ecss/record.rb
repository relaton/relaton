# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class Ecss
        # One page of the site as a unit record. The pages state the facts of
        # a unit as they stand at the reading and date two of them: the date
        # a board's data is stated as of, and the date the news of the
        # I-Branch was published. The status a record states is dated by the
        # page that states it where that page dates itself, and the site
        # states every unit it lists as its own: the one assignment of a
        # status is stated, and states no end.
        class Record
          # The body every unit of the register is a unit of, by its site
          SDO = { ref: "https://ecss.nl",
                  name: "European Cooperation for Space Standardization",
                  abbreviation: "ECSS" }.freeze

          # The body itself, and the body the news states decided the
          # formation of the I-Branch, as an organization and not a unit
          BODY = { ref: Ecss::ORGANIZATION,
                   name: "European Cooperation for Space Standardization",
                   abbreviation: "ECSS" }.freeze

          # The state the composition states a unit in: the site lists the
          # Steering Board and the Technical Authority as the entities ECSS
          # is composed of, and lists every branch and every discipline of
          # the Technical Authority as its own, and states no other state
          STATUS = "active"

          #
          # @param row [Hash] one unit row of the reading
          # @param snapshot [Relaton::Org::Parsers::Ecss::Snapshot] the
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
              identifiers: identifiers, names: names,
              abbreviations: abbreviations, status: status, parents: parents,
              members: members, events: events, sources: sources
            )
          end

          private

          attr_reader :row, :snapshot

          #
          # The register URI of the unit, from the key the reading gives it
          #
          # @return [String]
          def id
            format(Ecss::UNITS, key: row["key"])
          end

          def kind
            Unit::Kind.new(
              scheme: Ecss::SCHEME,
              concept: row["kind"],
              shared: shared_of(:kinds, row["kind"]),
              duration: Schemes.duration_of_term(Ecss::SCHEME, row["kind"]),
              source: source_of(row["kind_feed"]),
            )
          end

          # The identifiers the reading states: the one the unit's register
          # URI is minted from, which the scheme names canonical, and the
          # abbreviation the body prints beside the unit, where it states one
          def identifiers
            row["identifiers"].map do |identifier|
              Unit::Identifier.new(
                scheme: identifier["scheme"],
                notation: identifier["notation"],
                canonical: identifier_scheme(identifier["scheme"])["canonical"],
                source: source_of(row["kind_feed"]),
              )
            end
          end

          def identifier_scheme(name)
            Schemes.identifier_schemes(Ecss::SCHEME)
              .find { |entry| entry["scheme"] == name }
          end

          # The site states one name of a unit, in English
          def names
            row["names"].map do |text|
              Unit::Name.new(language: "en", text: text,
                             source: source_of(row["name_feed"]))
            end
          end

          # The short form the body prints beside a unit's own word, where
          # its page states one
          def abbreviations
            row.fetch("abbreviations", []).map do |text|
              Unit::Name.new(language: "en", text: text,
                             source: source_of(row["abbreviations_feed"]))
            end
          end

          # One assignment of a status: the composition states the unit as
          # its own, dated by the page that states it where that page states
          # the date its data is as of
          def status
            return [] unless row["status"]

            [Unit::StatusAssignment.new(
              status: shared_of(:status, STATUS),
              valid: Unit::Validity.new(from: row["status"]["from"]),
              source: source_of(row["status"]["feed"]),
              certainty: Ecss::STATED,
            )]
          end

          # The parent the site states: the body itself, for the units the
          # composition lists and the branches the news places in the ECSS
          # system, and the Technical Authority, for the disciplines its list
          # of area responsibles states
          def parents
            [parentage_of(row["parent"])]
          end

          def parentage_of(parent)
            parentage = if parent["organization"]
                          Unit::Parentage.new(
                            organization: Unit::Agent.new(**BODY),
                          )
                        else
                          Unit::Parentage.new(unit: unit_ref_of(parent))
                        end
            parentage.source = source_of(row["parent_feed"])
            parentage
          end

          def unit_ref_of(parent)
            Unit::UnitRef.new(ref: format(Ecss::UNITS, key: parent["unit"]))
          end

          # The seats a board's page states, one membership per organization
          # the page seats, over the role the page seats it with
          def members
            row.fetch("members", []).map do |member|
              Unit::Membership.new(
                member: member_agent_of(member),
                role: shared_of(:member_roles, member["role"]),
                source: source_of(member["feed"]),
              )
            end
          end

          def member_agent_of(member)
            Unit::Agent.new(
              ref: format(Ecss::MEMBER, slug: member["slug"]),
              name: member["name"],
              abbreviation: member["abbreviation"],
            )
          end

          # The events a reading holds: the formation the news of the
          # I-Branch states, decided by the body the news states decided it,
          # and dated by the date the news states it was published
          def events
            row.fetch("events", []).map do |event|
              Unit::Event.new(
                type: shared_of(:event_types, event["type"]),
                date: event["date"],
                decided_by: Unit::Agent.new(**BODY),
                certainty: Ecss::STATED,
                date_certainty: event["date"] ? Ecss::STATED : nil,
                source: source_of(event["feed"]),
              )
            end
          end

          # The pages a record was read from, in the order the reading read
          # them
          def sources
            row["feeds"].map { |feed| source_of(feed) }
          end

          def source_of(feed)
            @snapshot.source_of(feed)
          end

          # The shared value a scheme gives a value of the site, and the
          # value itself where no scheme knows it, so the record carries what
          # the site stated and #diagnostics reports it
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, Ecss::SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end
        end
      end
    end
  end
end
