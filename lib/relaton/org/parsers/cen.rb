# frozen_string_literal: true

require "fileutils"

module Relaton
  module Org
    module Parsers
      # Reads the CEN and CENELEC APEX register of technical bodies
      # (relaton/relaton#673) into unit records: the CEN register's reading of
      # the bodies of CEN and the CENELEC register's reading of the bodies of
      # CENELEC, one APEX system that addresses every body and every
      # organization of both by the one FSP_ORG_ID. A register's active view
      # states a reference, a title and the FSP_ORG_ID a body is addressed by;
      # its disbanded view states the same and, for a body it no longer holds,
      # the status Disbanded and a dated free-text note naming the successor
      # and the decision of the Technical Board. A body's scope and
      # secretariat are stated on its record page, and the subcommittees and
      # working groups under it on its structure page, so a reading takes
      # those pages where they were read.
      #
      # The register is an Oracle APEX application: the pages are HTML, and a
      # page states the pages it links to by an address that carries a checksum
      # of the session it was minted in. A reading therefore takes the pages as
      # they were read and reads the table each states, and a run follows the
      # links the page states in the session it minted them in. The two
      # registers list their own bodies beside the joint ones: the CENELEC
      # register also lists the bodies whose reference names CEN as its first
      # body, and a reading of the CENELEC register takes none of them — they
      # are the CEN register's, which states them too.
      #
      #   units = Relaton::Org::Parsers::Cen.parse(register, at: "2026-12-06",
      #                                            body: "cen",
      #                                            disbanded: disbanded,
      #                                            previous: units)
      #   units.flat_map(&:diagnostics)   # what no scheme supports
      #   Relaton::Org::Parsers::Cen.write(units, "register")
      class Cen
        autoload :Snapshot, "relaton/org/parsers/cen/snapshot"
        autoload :Record, "relaton/org/parsers/cen/record"

        # The two registers the parser reads, by the body each is the register
        # of: where its pages are published, what it names a body and an
        # organization by, the words its pages state for the kind of a body and
        # for the decision a disbanded note cites, and the URI a record of its
        # bodies is minted from. The kind words are the ones the pages state:
        # the CENELEC register states the Reporting Secretariat in the note its
        # active view carries, and the subcommittees, working groups and
        # workshops in the counts it states; it states no word for a Board Task
        # Force (BTTF) or a Board Working Group (BTWG), so their word is
        # carried and #diagnostics reports it. The FSP_ORG_ID the two registers
        # address a body and an organization by is one id space — BSI is the
        # organization 3578 whichever register states its secretariat — so the
        # organization URI a record mints is one for both.
        REGISTERS = {
          "cen" => {
            scheme: "cen",
            reference_scheme: "cen-reference",
            id_scheme: "cen-org-id",
            feed: "cen-apex-register",
            feed_url: "https://standards.cencenelec.eu/ords/f?p=CEN:6",
            disbanded: "cen-apex-register-disbanded",
            disbanded_url:
              "https://standards.cencenelec.eu/ords/f?p=205:6:::::" \
              "FSP_DISB,FSP_LANG_ID:YES,25",
            record: "cen-apex-record",
            record_url:
              "https://standards.cencenelec.eu/ords/f?p=205:7:::::" \
              "FSP_ORG_ID:%<id>s",
            structure: "cen-apex-structure",
            structure_url:
              "https://standards.cencenelec.eu/ords/f?p=205:29:::::" \
              "FSP_ORG_ID,FSP_LANG_ID:%<id>s,25",
            units: "https://relaton.org/units/cen/%<id>s",
            sdo: { ref: "https://www.cencenelec.eu", name: "CEN" }.freeze,
            board: { name: "CEN Technical Board", abbreviation: "BT" }.freeze,
            terms: {
              "TC" => "Technical Committee",
              "SC" => "Subcommittee",
              "WG" => "Working Group",
              "JWG" => "Joint Working Group (JWG)",
              "JTC" => "CEN-CENELEC Joint Technical Committee",
              "WS" => "CEN Workshop",
              "TF" => "Task Force",
            }.freeze,
            decision: /BT\s+[A-Z]?\d+\/\d{4}/,
          },
          "clc" => {
            scheme: "clc",
            reference_scheme: "clc-reference",
            id_scheme: "clc-org-id",
            feed: "clc-apex-register",
            feed_url: "https://standards.cencenelec.eu/ords/f?p=CENELEC:6",
            disbanded: "clc-apex-register-disbanded",
            disbanded_url:
              "https://standards.cencenelec.eu/ords/f?p=305:6:::::" \
              "FSP_DISB,FSP_LANG_ID:YES,25",
            record: "clc-apex-record",
            record_url:
              "https://standards.cencenelec.eu/ords/f?p=305:7:::::" \
              "FSP_ORG_ID:%<id>s",
            structure: "clc-apex-structure",
            structure_url:
              "https://standards.cencenelec.eu/ords/f?p=305:29:::::" \
              "FSP_ORG_ID,FSP_LANG_ID:%<id>s,25",
            units: "https://relaton.org/units/clc/%<id>s",
            sdo: { ref: "https://www.cencenelec.eu", name: "CENELEC" }.freeze,
            board: { name: "CENELEC Technical Board",
                     abbreviation: "BT" }.freeze,
            terms: {
              "TC" => "Technical Committee",
              "SC" => "Subcommittee",
              "WG" => "Working Group",
              "SR" => "Reporting Secretariat",
              "JTC" => "CEN-CENELEC Joint Technical Committee",
              "JWG" => "Joint Working Group (JWG)",
              "WS" => "Workshop",
            }.freeze,
            decision: /\bD\d+\/[A-Z]?\d+\b/,
            own_reference: %r{\ACLC/},
          },
        }.freeze

        # The schemes the registers name a body and an organization by, and the
        # lookups that take a record of either register
        ID_SCHEMES = REGISTERS.values.map { |r| r[:id_scheme] }.freeze
        REFERENCE_SCHEMES =
          REGISTERS.values.map { |r| r[:reference_scheme] }.freeze

        # The headings the register prints over the fields a record reads: the
        # committee and its title on every listing row, the status and the note
        # on the disbanded view, and the scope, the secretariat and the CCMC
        # programme manager on a record page
        COMMITTEE = "Committee"
        TITLE = "Title"
        STATUS = "Status"
        REMARK = "Remark"
        SCOPE = "Scope"
        SECRETARIAT = "Secretariat"
        MANAGER = "CCMC Programme Manager"

        # The body a structure page states a unit is under, which no heading
        # names: the page is the body's own
        PARENT = "parent"

        # The register URIs the parser mints: one per body a joint reference
        # names a unit a committee of; and one per organization the register
        # numbers, which it publishes no URI for
        BODIES = "https://relaton.org/orgs/%<body>s"
        ORGANIZATIONS = "https://relaton.org/orgs/cen/%<id>s"

        STATED = "stated"
        INFERRED = "inferred"
        ACTIVE = "active"
        CONCLUDED = "concluded"
        CONCLUSION = "conclusion"
        REPLACEMENT = "replacement"

        # The statuses a register states a body ended in: a reading that no
        # longer states a body adds nothing to a record that already holds one
        ENDED = [CONCLUDED, "replaced"].freeze

        # The status the status scheme gives the note that names a successor
        SUCCESSOR_STATUS = "note naming a successor"

        # A date as the register writes it in a note
        DATE = /\d{4}-\d{2}-\d{2}/

        # A reference as a note writes the body that succeeded one, with the
        # designation that makes it a reference and not a word: a body's word
        # and its slashes, then the kind and the number, and the working group
        # a committee of several bodies holds
        REFERENCE = %r{
          (?:[A-Z][A-Z0-9-]*[/\ ])+
          (?:TC|JTC|JWG|WS|SC|WG|SR)(?:\ \d+)?
          (?:[/\ ](?:TC|SC|WG)\ \d+)*
          (?![a-z])
        }x

        # The words a note names the body that succeeded one by, whatever
        # case the note writes them in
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

        class << self
          # A reading takes four feeds where the ISO reader takes one: the
          # active view, the disbanded view, and the record and structure pages
          # of the bodies whose fields and whose children were read. The body
          # names the register the reading reads, which names the pages, the
          # schemes and the words the records state
          # rubocop:disable Metrics/ParameterLists

          #
          # The unit records of one reading of a register: those its pages
          # state, each with the history its previous record held, then those
          # the reading drops, concluded from the pair of snapshots, and the
          # predecessor edges of the successors the disbanded notes name
          #
          # @param content [String] the register's active view
          # @param at [String] when the pages were fetched
          # @param body [String] the register the reading reads
          # @param disbanded [String, nil] the register's disbanded view
          # @param records [Hash{String => String}] the record page of each
          #   body read, by the FSP_ORG_ID the caller read it for
          # @param structures [Hash{String => String}] the structure page of
          #   each body read, by the FSP_ORG_ID the caller read it for
          # @param previous [Array<Relaton::Org::Unit>] the records of the
          #   previous snapshot, of every register the register holds
          # @return [Array<Relaton::Org::Unit>]
          def parse(content, at:, body: "cen", disbanded: nil, records: {},
                    structures: {}, previous: [])
            register = REGISTERS.fetch(body)
            snapshot = snapshot_of(content, register, at, disbanded, records,
                                   structures)
            earlier = earlier_of(previous, register)
            units = stated_of(snapshot, earlier) +
              dropped_of(earlier, snapshot)
            Parsers::Provenance.stamp(link(units), at: at, parser: name)
          end
          # rubocop:enable Metrics/ParameterLists

          #
          # Writes the records of a snapshot as the register's files: one YAML
          # file per unit, named by the FSP_ORG_ID the register addresses it by
          #
          # @param units [Array<Relaton::Org::Unit>]
          # @param dir [String] the directory, made where it is absent
          # @return [Array<String>] the paths written
          def write(units, dir)
            FileUtils.mkdir_p(dir)
            units.map do |unit|
              path = File.join(dir, "#{id_of(unit)}.yaml")
              File.write(path, unit.to_yaml)
              path
            end
          end

          private

          # One reading of the register's pages
          def snapshot_of(content, register, at, disbanded, records,
                          structures) # rubocop:disable Metrics/ParameterLists
            Snapshot.new(content,
                         register: register,
                         at: at,
                         disbanded: disbanded,
                         records: records,
                         structures: structures)
          end

          # The previous records the register wrote, by the FSP_ORG_ID the
          # register addresses each by
          def earlier_of(previous, register)
            previous.select { |unit| stated_by?(unit, register) }
              .to_h { |unit| [id_of(unit), unit] }
          end

          # Whether a record is one the register wrote: the reference scheme
          # the register names its records by
          def stated_by?(unit, register)
            unit.identifiers.any? do |identifier|
              identifier.scheme == register[:reference_scheme]
            end
          end

          # The units the pages state, each carrying what the register
          # already held of it; a unit stated here leaves the previous records
          def stated_of(snapshot, earlier)
            snapshot.rows.values.map do |row|
              unit = Record.new(row, snapshot: snapshot).unit
              carry(earlier.delete(row["id"]), unit)
            end
          end

          # The units the reading dropped: those of the previous records that
          # this reading did not state
          def dropped_of(earlier, snapshot)
            earlier.values.map { |unit| conclude(unit, snapshot) }
          end

          # A unit the register already held: its record keeps the statuses and
          # the events the register had. The register states the status a body
          # stands in and, for a disbanded body, the event of its disbandment,
          # so a status this reading states differently needs no event of its
          # own and none is inferred
          def carry(earlier, unit)
            return unit unless earlier

            from = last_status_of(earlier)
            to = last_status_of(unit)
            unit.status = earlier.status + (from == to ? [] : unit.status)
            unit.events = earlier.events + unit.events
            unit
          end

          def last_status_of(unit)
            unit.status.last&.status
          end

          # A unit the register dropped: the record the register held, with the
          # status the pair of readings infers and the event that concludes it.
          # The register dates no removal from the active view, so the event is
          # dated by the snapshot that first missed the unit, and a record that
          # already states the body ended is carried as it stands
          def conclude(earlier, snapshot)
            return earlier if ended?(earlier)

            Parsers::SnapshotRule.conclude(
              earlier, snapshot.at,
              assignment: concluded_assignment_of(snapshot),
              event: conclusion_of(earlier, snapshot),
              sources: [snapshot.source]
            )
          end

          # Whether a record already states the body ended
          def ended?(unit)
            ENDED.include?(last_status_of(unit))
          end

          # The status the pair of readings infers, dated by the later one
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

          # The pair of readings an inferred event is read from, stated as the
          # document the register read them in: an event holds no source of its
          # own
          def snapshots_of(earlier, snapshot)
            register = snapshot.register
            Unit::DocumentRef.new(
              ref: register[:feed_url],
              identifier: "previous sha256:#{digest_of(earlier, register)}; " \
                          "current sha256:#{snapshot.sha256}",
            )
          end

          # The digest of the register a previous record was last read from,
          # where the record states one
          def digest_of(unit, register)
            unit.sources.reverse
              .find { |source| source.feed == register[:feed] }&.sha256
          end

          # The FSP_ORG_ID the register addresses a unit by, read from the
          # record's own identifier, whichever register wrote it
          def id_of(unit)
            unit.identifiers
              .find { |identifier| ID_SCHEMES.include?(identifier.scheme) }
              .notation
          end

          # The predecessor edges the disbanded notes state: a successor the
          # reading holds gains an event of the kind its predecessor's event is,
          # dated and decided as the predecessor's note states, unless it
          # already states that predecessor, and the successor's edge names the
          # record's register URI; a successor the register does not state is
          # left as the note writes it
          def link(units)
            held = units.to_h { |unit| [reference_of(unit), unit] }
            units.each do |unit|
              unit.events = unit.events.map do |event|
                linked(event, unit, held)
              end
            end
            units
          end

          def linked(event, unit, held)
            return event if event.successors.empty?

            event.successors = event.successors.map do |successor|
              successor_of(successor, event, unit, held)
            end
            event
          end

          # A successor the reading holds: the edge names the record's register
          # URI, and the record states the predecessor once
          def successor_of(successor, event, unit, held)
            target = held[successor.notation]
            return successor unless target

            state_predecessor(target, event, unit)
            Unit::UnitRef.new(
              ref: target.id,
              scheme: reference_scheme_of(target),
              notation: successor.notation,
            )
          end

          def state_predecessor(target, event, unit)
            return if predecessor_stated?(target, unit)

            target.events = target.events + [predecessor_event(event, unit)]
          end

          def predecessor_stated?(unit, predecessor)
            unit.events.any? do |event|
              event.predecessors.any? { |ref| ref.ref == predecessor.id }
            end
          end

          def predecessor_event(event, unit)
            Unit::Event.new(
              type: event.type,
              date: event.date,
              decided_by: event.decided_by,
              decision: event.decision,
              predecessors: [Unit::UnitRef.new(
                ref: unit.id,
                scheme: reference_scheme_of(unit),
                notation: reference_of(unit),
              )],
              certainty: STATED,
            )
          end

          # The reference the register states a unit by, read from the record's
          # own identifier, whichever register wrote it
          def reference_of(unit)
            reference_identifier_of(unit)&.notation
          end

          def reference_scheme_of(unit)
            reference_identifier_of(unit).scheme
          end

          def reference_identifier_of(unit)
            unit.identifiers.find do |identifier|
              REFERENCE_SCHEMES.include?(identifier.scheme)
            end
          end
        end
      end
    end
  end
end
