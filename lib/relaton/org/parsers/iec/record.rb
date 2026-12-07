# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class Iec
        # One row of the list as a unit record. The list states the facts of a
        # unit as they stand at the snapshot and dates none of them but the
        # event a remark states, so no fact here carries an interval but the
        # status such an event dates: an interval with no end is the record's
        # way of saying a fact still holds.
        class Record
          # The body every unit of the list is a unit of, by its site
          SDO = { ref: "https://www.iec.ch", name: "IEC" }.freeze

          # The reference carries the kind of a unit in its grammar and the list
          # has no type column: each word of that grammar, as the kinds scheme
          # holds the IEC term for it. A working group, a joint working group
          # and a project or maintenance team are held because the identifier
          # schemes hold references of those forms, though the list states no
          # row of its own for one
          TERMS = {
            "TC" => "Technical committee",
            "SC" => "Subcommittee",
            "PC" => "Project committee",
            "JPC" => "Joint Project Committee (JPC)",
            "SyC" => "Systems committee",
            "JSyC" => "Systems committee",
            "SEG" => "Standardization Evaluation Group",
            "TA" => "Technical Area",
            "WG" => "Working group",
            "JWG" => "Working group",
            "PT" => "Project team",
            "MT" => "maintenance team",
            "JTC" => "Joint technical committee",
            "JSC" => "JTC subcommittee",
            "CIS" => "CISPR and CIS/A … CIS/I",
            "CISPR" => "CISPR and CIS/A … CIS/I",
          }.freeze

          # The shared event a status of the disbanded table is: a unit that
          # ended is concluded and a unit another stands in the place of is
          # replaced, so the event follows the status the record assigns
          EVENTS = {
            CONCLUDED => CONCLUSION,
            REPLACED => "replacement",
          }.freeze
          MERGER = "merger"

          # The word a remark states a merger by
          MERGED = /\bmerged\b/i

          # The status a word of the disbanded table holds where the remark
          # names no successor: the status scheme maps Obsolete to replaced, and
          # an obsolete unit nothing stands in the place of is concluded
          # (iec.md section 4)
          ENDED = { "Obsolete" => CONCLUDED }.freeze

          # The bodies a remark states decided an event, by the token the list
          # writes them by (iec.md section 4)
          DECIDED_BY = {
            "SMB" => { name: "Standardization Management Board",
                       abbreviation: "SMB" },
            "CA" => { name: "Committee of Action", abbreviation: "CA" },
          }.freeze

          # The words of the clause of a remark that states what happened to the
          # unit, which is where the list writes the decision and its date
          LIFECYCLE = /\b(?:merged|transformed|transferred|disbanded
                           |taken\s+over|concluded)\b/ix

          # A date as a remark writes it: with the day, the month or the year
          # and the month, in either of the separators the list uses, and with
          # the second day of a two-day meeting left out
          DATE_IN_REMARK = /\b(\d{4})(?:-(\d{2})(?:-(\d{2}))?
                                      |\/(\d{2})(?:-(\d{2}))?)
                              (?:\/\d{2})?\b/x

          #
          # @param row [Hash] one row of the list
          # @param snapshot [Relaton::Org::Parsers::Iec::Snapshot] the reading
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
              parents: parents, events: events, sources: [snapshot.source]
            )
          end

          private

          attr_reader :row, :snapshot

          #
          # The register URI of the unit, from the internal identifier the list
          # gives it and else from its reference
          #
          # @return [String]
          def id
            format(UNITS, id: snapshot.id_of(row["reference"]))
          end

          def kind
            concept = TERMS.fetch(term, term)
            shared = shared_of(:kinds, concept)
            Unit::Kind.new(
              scheme: SCHEME, concept: concept, shared: shared,
              duration: Schemes.duration_of_term(SCHEME, concept)
            )
          end

          # The word of the reference that is a kind of unit: the first one the
          # terms hold in the part of the reference that names the unit, else
          # the first one they hold anywhere in it, so that a CISPR
          # subcommittee written CIS/A is read, and else the first word that
          # names no body, so that a kind the terms lack is reported on the
          # record and not lost. Where every word names a body, the reference
          # states no kind and the record states none
          def term
            words_of(parts.last).find { |word| TERMS.key?(word) } ||
              words.find { |word| TERMS.key?(word) } ||
              (words - bodies).first
          end

          def words_of(part)
            part.split(/\s+/)
          end

          def words
            parts.flat_map { |part| words_of(part) }
          end

          def parts
            row["reference"].split("/")
          end

          # The bodies the reference names a unit a committee of: the leading
          # word of each of its parts that names a body the schemes hold, and
          # never a word that is a kind of unit, because the terms hold it
          def bodies
            parts.map { |part| words_of(part).first }
              .select { |word| body?(word) }
              .uniq
          end

          def body?(word)
            Schemes.bodies(:kinds).include?(word.downcase)
          end

          def identifiers
            [reference_identifier] + iso_identifiers + org_identifiers
          end

          # The reference as the list prints it, kept whole
          def reference_identifier
            Unit::Identifier.new(
              scheme: REFERENCE_SCHEME, notation: row["reference"],
              canonical: identifier_scheme(REFERENCE_SCHEME)["canonical"]
            )
          end

          # The reference of a joint committee and of its subcommittees, which
          # the register of ISO holds too, by the scheme ISO names it by: the
          # index resolves this record and the ISO record of one unit by it,
          # because a unit has one record at the index however many registers
          # hold it (relaton/relaton#661). It is not canonical here: the
          # canonical identifier of an IEC record is the reference IEC prints
          def iso_identifiers
            return [] unless joint?

            [Unit::Identifier.new(scheme: ISO_REFERENCE_SCHEME,
                                  notation: row["reference"])]
          end

          # The internal identifier the dashboard link of a row carries, which
          # the table of current committees alone states
          def org_identifiers
            return [] unless row["id"]

            [Unit::Identifier.new(
              scheme: ORG_ID_SCHEME, notation: row["id"],
              canonical: identifier_scheme(ORG_ID_SCHEME)["canonical"]
            )]
          end

          def identifier_scheme(name)
            Schemes.identifier_schemes(SCHEME)
              .find { |entry| entry["scheme"] == name }
          end

          # The list states one name of a unit, in English, and no French one
          def names
            return [] unless row["title"]

            [Unit::Name.new(language: "en", text: row["title"])]
          end

          # A unit of the table of current committees is active, and the list
          # dates nothing about it; a unit of the disbanded table holds the
          # status its word maps to, from the date its remark states where it
          # states one
          def status
            return [assignment_of(ACTIVE)] unless row["status"]

            [assignment_of(status_of, date_of)]
          end

          def assignment_of(status, from = nil)
            Unit::StatusAssignment.new(
              status: status,
              valid: from && Unit::Validity.new(from: from),
              source: snapshot.source,
              certainty: STATED,
            )
          end

          # The shared status of the word the disbanded table states
          def status_of
            shared = shared_of(:status, row["status"])
            return shared unless successors.empty?

            ENDED.fetch(row["status"], shared)
          end

          # The parent of a unit: the body it is under, as the ordering key of
          # its row states it; the two bodies a joint committee is a committee
          # of, which the reference names; and IEC itself, held as an
          # organization, over a root
          def parents
            return [parentage_of(row["parent"])] if row["parent"]
            return bodies.map { |body| parentage_of_body(body) } if joint?

            [parentage_of_body(SDO[:name])]
          end

          # Whether the reference names two bodies the unit is a committee of
          def joint?
            bodies.length > 1
          end

          def parentage_of(reference)
            Unit::Parentage.new(unit: snapshot.unit_ref_of(reference))
          end

          def parentage_of_body(body)
            Unit::Parentage.new(
              organization: Unit::Agent.new(
                ref: format(ORGANIZATIONS, body: body.downcase),
                abbreviation: body,
              ),
            )
          end

          # The event that ended a unit, which a row of the disbanded table
          # states and a row of the current table does not: the type follows the
          # status the record assigns, unless the remark states a merger; the
          # date, the deciding body and the decision are those the remark
          # states, and a remark that states none leaves the event without them
          def events
            return [] unless row["status"]

            [Unit::Event.new(
              type: event_type_of, date: date_of,
              decided_by: decided_by, decision: decision,
              successors: event_successors, certainty: STATED,
              date_certainty: date_of ? STATED : nil
            )]
          end

          def event_successors
            successors.map { |reference| snapshot.unit_ref_of(reference) }
          end

          def event_type_of
            return MERGER if remark.match?(MERGED)

            EVENTS.fetch(status_of, STATE_CHANGE)
          end

          # The date of the event, from the clause of the remark that states it
          def date_of
            match = DATE_IN_REMARK.match(clause)
            return nil unless match

            [match[1], match[2] || match[4], match[3] || match[5]]
              .compact.join("-")
          end

          # The clause of a remark that states what happened to the unit, which
          # is where the list writes the decision and its date. A remark that
          # is a log of several matters states no such clause, and the event
          # then states no date and no decision
          def clause
            remark.lines.find { |line| line.match?(LIFECYCLE) } || ""
          end

          # The reference a remark cites for the event: the parenthetical it
          # puts after the successor, else the text before the colon of the
          # clause that states the event, which is where the list writes a
          # decision numbered with its date
          def decision
            text = parenthetical || clause[/\A([^:]+):/, 1]
            Unit::DocumentRef.new(identifier: text.strip) if text
          end

          def parenthetical
            clause[/\(([^()]*)\)/, 1]
          end

          def decided_by
            body = DECIDED_BY.find do |token, _|
              clause.match?(/\b#{Regexp.escape(token)}\b/)
            end
            Unit::Agent.new(**body.last) if body
          end

          def successors
            @successors ||= snapshot.successors_in(remark, row["reference"])
          end

          def remark
            row["remark"].to_s
          end

          # The shared value a scheme gives a value of the list, and the value
          # itself where no scheme knows it, so the record carries what the list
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
