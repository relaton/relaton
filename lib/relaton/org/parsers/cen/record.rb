# frozen_string_literal: true

module Relaton
  module Org
    module Parsers
      class Cen
        # One body of the register as a unit record: the reference and the
        # FSP_ORG_ID every view states, the title, and the kind the grammar of
        # the reference carries; and, where the reading read the body's own
        # pages, the scope and the secretariat its record page states and the
        # body whose structure page states it under another.
        #
        # The register states the status of a body by the view it is in: the
        # active view lists the bodies that stand, the disbanded view the
        # bodies that do not, each with the status Disbanded and, where the
        # register holds one, the note the decision was recorded in. The note
        # is free text, so the record reads from it what the research file
        # documents and holds the rest as the note writes it: the date is the
        # first date of the note's first statement, the decision the first
        # Technical Board decision the note cites, and the successor the body a
        # transfer, a conversion or a replacement names. A note that cites no
        # decision is held whole as the event's decision text, and no date, no
        # decision and no successor is inferred.
        class Record
          # The body the register is the register of, by its site
          SDO = { ref: "https://www.cencenelec.eu", name: "CEN" }.freeze

          # The register's word for the kind of a body, read from the last part
          # of the reference, as the kinds scheme holds the CEN term for it:
          # CEN/TC n, CEN/TC n/SC m, CEN/TC n/WG p, CEN/CLC/JTC n,
          # CEN/CLC/JWG n and CEN/WS NAME. CEN/SS nnn is the kind the research
          # leaves not established, so the word is carried, no shared kind is
          # set for it, and #diagnostics reports it
          TERMS = {
            "TC" => "Technical Committee",
            "SC" => "Subcommittee",
            "WG" => "Working Group",
            "JWG" => "Joint Working Group (JWG)",
            "JTC" => "CEN-CENELEC Joint Technical Committee",
            "WS" => "CEN Workshop",
            "TF" => "Task Force",
          }.freeze

          # The body that decides the disbandment of a technical committee
          # (cen.md section 4), as its decision reference names it
          TECHNICAL_BOARD = { name: "CEN Technical Board",
                              abbreviation: "BT" }.freeze

          # A date as the register writes it in a note
          DATE = /\d{4}-\d{2}-\d{2}/

          # A decision of the Technical Board as a note cites it, with the
          # reference the board gives it
          DECISION = /BT\s+[A-Z]?\d+\/\d{4}/

          # A reference as a note writes the body that succeeded one, with the
          # designation that makes it a reference and not a word: a body's
          # word and its slashes, then the kind and the number, and the working
          # group a committee of several bodies holds
          REFERENCE = %r{
            (?:[A-Z][A-Z0-9-]*[/\ ])+
            (?:TC|JTC|JWG|WS|SC|WG)(?:\ \d+)?
            (?:[/\ ](?:TC|SC|WG)\ \d+)*
            (?![a-z])
          }x

          # The words a note names the body that succeeded one by, as the
          # research file documents them (cen.md section 4), whatever case the
          # note writes them in
          SUCCESSOR = %r{
            (?i:(?:became|
                   converted\ into|
                   transfert\ of\ WIs\ to|
                   transfer\ of\ WIs\ to|
                   transferred\ (?:to|into)|
                   replaced\ by|
                   covered\ by))
            \s+(?<reference>#{REFERENCE})
          }x

          # The shared role of the staff post a record page names a person in
          MANAGER_ROLE = "manager"

          #
          # @param row [Hash] one body of the reading
          # @param snapshot [Relaton::Org::Parsers::Cen::Snapshot] the reading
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
              parents: parents, posts: posts, secretariats: secretariats,
              scope: scope, events: events, sources: snapshot.sources_of(row)
            )
          end

          private

          attr_reader :row, :snapshot

          #
          # The register URI of the unit, from the FSP_ORG_ID the register
          # addresses it by
          #
          # @return [String]
          def id
            format(UNITS, id: row["id"])
          end

          def kind
            shared = if Schemes.known?(:kinds, SCHEME, concept)
                       shared_of(:kinds, concept)
                     end
            Unit::Kind.new(
              scheme: SCHEME,
              concept: concept,
              shared: shared,
              duration: Schemes.duration_of_term(SCHEME, concept),
            )
          end

          # The CEN term for the kind of a body, which only its reference
          # states: the register's word where the terms hold it, and the word
          # itself where they do not, so that a kind the scheme lacks is
          # reported on the record and not lost
          def concept
            TERMS.fetch(term, term)
          end

          # The word of the reference that is a kind of body: the first word of
          # its last part, as the register writes CEN/TC 250/WG 5 and
          # CEN/CLC/JTC 21
          def term
            word_of(reference.split("/").last)
          end

          def word_of(segment)
            segment.split(/\s+/).first
          end

          def reference
            row[COMMITTEE]
          end

          # The reference whole, as the register prints it, and the
          # FSP_ORG_ID beside it
          def identifiers
            [identifier(REFERENCE_SCHEME, reference),
             identifier(ID_SCHEME, row["id"])]
          end

          def identifier(scheme, notation)
            Unit::Identifier.new(
              scheme: scheme,
              notation: notation.to_s,
              canonical: identifier_scheme(scheme)["canonical"],
            )
          end

          def identifier_scheme(name)
            Schemes.identifier_schemes(SCHEME)
              .find { |entry| entry["scheme"] == name }
          end

          # The register states one title of a body, in English
          def names
            title = row[TITLE]
            return [] if title.nil? || title.empty?

            [Unit::Name.new(language: "en", text: title)]
          end

          def status
            disbanded? ? [disbanded_assignment] : [active_assignment]
          end

          # The register states no status in its active view and dates none:
          # a body the view lists stands, and the snapshot dates the reading
          def active_assignment
            Unit::StatusAssignment.new(
              status: ACTIVE, source: source, certainty: STATED,
            )
          end

          # The register states a disbanded body Disbanded, and where its note
          # names a successor replaced; the note dates the change where it
          # carries a date
          def disbanded_assignment
            Unit::StatusAssignment.new(
              status: shared_of(:status, disbanded_status),
              valid: dated && Unit::Validity.new(from: dated),
              source: source,
              certainty: STATED,
            )
          end

          def disbanded_status
            successor ? SUCCESSOR_STATUS : row[STATUS]
          end

          # The disbanded view is the one that states a status
          def disbanded?
            row.key?(STATUS)
          end

          # The page the status of the body was read from: the first one the
          # reading read of it
          def source
            snapshot.sources_of(row).first
          end

          # The parents of the unit: the bodies its reference states it is a
          # committee of, where it names more than one, and the committee whose
          # structure page states it under another. A joint working group is a
          # unit of every body its reference names and of the committee it works
          # under, and a unit of one body is a root
          def parents
            organizations + committees
          end

          def organizations
            return [] if bodies.length < 2

            bodies.map do |body|
              Unit::Parentage.new(organization: Unit::Agent.new(
                ref: format(BODIES, body: body.downcase),
                abbreviation: body,
              ))
            end
          end

          def committees
            parent = row[PARENT]
            return [] unless parent

            [Unit::Parentage.new(
              unit: Unit::UnitRef.new(ref: format(UNITS, id: parent)),
            )]
          end

          # The bodies the reference names before the part that states the kind
          # of the unit, where it states a kind the terms hold: a reference of
          # one body names one, and a reference of an associated body, which
          # states no kind, names none
          def bodies
            segments = reference.split("/")
            kind = segments.index { |segment| TERMS.key?(word_of(segment)) }
            kind ? segments.first(kind).uniq : []
          end

          def scope
            text = row[SCOPE]
            return [] if text.nil? || text.empty?

            [Unit::Scope.new(language: "en", text: text)]
          end

          # The CEN Member that holds the secretariat, by the abbreviation the
          # record page prints and the number the register gives it
          def secretariats
            member = row[SECRETARIAT]
            return [] unless member

            [Unit::Secretariat.new(organization: Unit::Agent.new(
              ref: row["#{SECRETARIAT} id"] &&
                   format(ORGANIZATIONS, id: row["#{SECRETARIAT} id"]),
              abbreviation: member,
            ))]
          end

          def posts
            manager = row[MANAGER]
            return [] if manager.nil? || manager.empty?

            [Unit::Post.new(role: MANAGER_ROLE,
                            holder: Unit::Agent.new(name: manager))]
          end

          def events
            return [] unless disbanded?

            [Unit::Event.new(
              type: successor ? REPLACEMENT : CONCLUSION,
              date: dated,
              decided_by: decided_by,
              decision: decision,
              successors: successors,
              certainty: STATED,
              date_certainty: dated ? STATED : nil,
            )]
          end

          def decided_by
            return nil unless decision_reference

            Unit::Agent.new(**TECHNICAL_BOARD)
          end

          # The decision the event cites: the Technical Board's decision where
          # the note cites one, and where it does not, the note itself, whole,
          # as the only account of the decision the register holds
          def decision
            return nil unless noted?

            Unit::DocumentRef.new(identifier: decision_reference || note)
          end

          def successors
            return [] unless successor

            [Unit::UnitRef.new(scheme: REFERENCE_SCHEME, notation: successor)]
          end

          def note
            row[REMARK].to_s.strip
          end

          # Whether the register states a note: it fills the remark of a body
          # it holds none for with a blank
          def noted?
            note.match?(/[[:alnum:]]/)
          end

          # The first line of the note: the register writes one statement a
          # line, and the statements after the first record other events of the
          # body's life, an announcement of the disbandment to come, a change
          # of secretary or a revision of its scope, so the date of the
          # disbandment is read from the first alone
          def statement
            note.lines.first.to_s
          end

          def dated
            statement[DATE]
          end

          def decision_reference
            note[DECISION]
          end

          def successor
            note[SUCCESSOR, :reference]
          end

          # The shared value a scheme gives a value of the register, and the
          # value itself where no scheme knows it, so the record carries what
          # the register stated and #diagnostics reports it
          def shared_of(scheme, value)
            resolved = Schemes.resolve(scheme, SCHEME, value, at: id)
            resolved.is_a?(Schemes::Diagnostic) ? value : resolved
          end
        end
      end
    end
  end
end
