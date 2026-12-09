require "digest"
require "tmpdir"

# The register of technical bodies on 2026-12-06, cut to the rows
# that cover every shape its pages hold. The active view states seven bodies: a
# technical committee, a joint technical committee, a joint working group of
# three bodies, a body whose kind the register states as CEN/SS, and
# three technical committees a disbanded note names as successors. The
# disbanded view states six: the model case of the issue, with a dated note, a
# successor and a decision of the Technical Board; a body whose note carries a
# date and a successor and no decision; one whose note cites a decision and
# names a successor and carries no date; one whose successor the register does
# not state; and one the register states Disbanded with no note at all. The
# record page states the scope, the secretariat and the CCMC programme manager
# of the technical committee, and its structure page the subcommittee and the
# working group under it.
#
# The previous snapshot is the same active view with CEN/TC 1 still in it and
# with CEN/TC 180 still active. The register dates no removal from the active
# view, so the fact the snapshot rule needs is stated on those records.
CEN_REGISTER = "fixtures/cen-register.html".freeze
CEN_PREVIOUS = "fixtures/cen-register-previous.html".freeze
CEN_DISBANDED = "fixtures/cen-register-disbanded.html".freeze
CEN_RECORD = "fixtures/cen-record-6231.html".freeze
CEN_STRUCTURE = "fixtures/cen-structure-6231.html".freeze
CEN_AT = "2026-12-06".freeze
CEN_EARLIER = "2026-11-06".freeze

SCOPE_TEXT = "Standardization of structural and geotechnical design rules " \
             "for building and civil engineering works taking into account " \
             "the relationship between design rules and the assumptions to " \
             "be made for materials, execution and control.".freeze

# The CENELEC register of the same APEX system on 2026-12-09, cut the same
# way. The active view states seven bodies the register reads — a board task
# force, two reporting secretariats, the technical committee whose record and
# structure pages the reading takes, a subcommittee, a workshop and the joint
# working group of CLC and ETSI — and the joint body the CEN register states,
# whose row the reading takes none of. The disbanded view states four: the
# task force whose note names the successor the active view does not hold and
# cites the decision of the Board, the board working group the register holds
# no note on, the task force whose note names the successor by the kind word
# alone, and the technical committee whose dated note transfers its work to a
# reporting secretariat the reading holds. The record page states the scope,
# the secretariat and the CCMC programme manager of the technical committee,
# and its structure page the two working groups under it.
CLC_REGISTER = "fixtures/clc-register.html".freeze
CLC_DISBANDED = "fixtures/clc-register-disbanded.html".freeze
CLC_RECORD = "fixtures/clc-record-1257145.html".freeze
CLC_STRUCTURE = "fixtures/clc-structure-1257145.html".freeze
CLC_AT = "2026-12-09".freeze

CLC_SCOPE_TEXT = "To prepare harmonized standards giving specifications and " \
                 "application rules for rotating machines based on IEC " \
                 "publication 34 \"Rotating electrical machines\" and its " \
                 "parts and also standards relating to the mechanical " \
                 "vibration of these machines. New work is concentrated only " \
                 "on subjects which have not already been proposed to IEC " \
                 "TC 2 or to one of its Working Groups.".freeze

describe Relaton::Org::Parsers::Cen do
  def parse(register: CEN_REGISTER, at: CEN_AT, disbanded: CEN_DISBANDED,
            previous: [])
    Relaton::Org::Parsers::Cen.parse(
      feed(register),
      at: at,
      disbanded: disbanded && feed(disbanded),
      records: { "6231" => feed(CEN_RECORD) },
      structures: { "6231" => feed(CEN_STRUCTURE) },
      previous: previous,
    )
  end

  def references_of(refs)
    refs.map { |ref| [ref.notation, ref.ref] }
  end

  let(:units) { parse }
  let(:tc) { unit_of(units, "CEN/TC 250") }

  it "states one record per body the pages state" do
    expect(units.length).to eq(15)
    expect(units.map(&:id).uniq.length).to eq(15)
  end

  it "gives each unit the register URI of the FSP_ORG_ID the register " \
     "addresses it by" do
    expect(units.map(&:id)).to eq(
      %w[855949 887985 982066 6113 6187 6229 6231 399170 5985 6031 6239 637692
         6349 6455 954086].map { |id| "https://relaton.org/units/cen/#{id}" },
    )
  end

  it "reads the kind of each body from the grammar of its reference" do
    expect(units.map do |unit|
      [unit.identifiers.first.notation, unit.kind.concept, unit.kind.shared,
       unit.kind.duration]
    end).to eq(
      [
        ["CEN/CLC/ETSI/JWG eAcc", "Joint Working Group (JWG)", "working-group",
         "time-bound"],
        ["CEN/CLC/JTC 5", "CEN-CENELEC Joint Technical Committee",
         "joint-technical-committee", "standing"],
        ["CEN/SS C20", "SS", nil, nil],
        ["CEN/TC 131", "Technical Committee", "technical-committee",
         "standing"],
        ["CEN/TC 206", "Technical Committee", "technical-committee",
         "standing"],
        ["CEN/TC 248", "Technical Committee", "technical-committee",
         "standing"],
        ["CEN/TC 250", "Technical Committee", "technical-committee",
         "standing"],
        ["ASD/MAT", "MAT", nil, nil],
        ["CEN/TC 1", "Technical Committee", "technical-committee", "standing"],
        ["CEN/TC 47", "Technical Committee", "technical-committee", "standing"],
        ["CEN/TC 258", "Technical Committee", "technical-committee",
         "standing"],
        ["CEN/TC 382", "Technical Committee", "technical-committee",
         "standing"],
        ["ECISS/TC 9", "Technical Committee", "technical-committee",
         "standing"],
        ["CEN/TC 250/SC 1", "Subcommittee", "subcommittee", "standing"],
        ["CEN/TC 250/WG 5", "Working Group", "working-group", "time-bound"],
      ],
    )
  end

  it "resolves every word of the reference grammar through the kinds scheme" do
    Relaton::Org::Parsers::Cen::REGISTERS["cen"][:terms].each_value do |term|
      expect(Relaton::Org::Schemes.known?(:kinds, "cen", term)).to be(true)
    end
  end

  it "keeps the reference whole as the canonical identifier, with the " \
     "FSP_ORG_ID beside it" do
    expect(tc.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq(
      [["cen-reference", "CEN/TC 250", true], ["cen-org-id", "6231", nil]],
    )
  end

  it "names a body in English as the register does" do
    expect(tc.names.map { |name| [name.language, name.text] })
      .to eq([["en", "Structural Eurocodes"]])
  end

  it "states a body the active view lists active, with where it was read" do
    assignment = tc.status.first
    expect(assignment.status).to eq("active")
    expect(assignment.certainty).to eq("stated")
    expect(assignment.valid).to be_nil
    expect([assignment.source.feed, assignment.source.at]).to eq(
      ["cen-apex-register", CEN_AT],
    )
  end

  it "states the body whose structure page states the unit under it" do
    child = unit_of(units, "CEN/TC 250/WG 5")
    expect(child.parents.map { |parent| parent.unit.ref })
      .to eq(["https://relaton.org/units/cen/6231"])
    expect(child.parents.map(&:organization)).to all(be_nil)
    expect(unit_of(units, "CEN/TC 250/SC 1").parents.map(&:unit))
      .to eq(child.parents.map(&:unit))
    expect(tc.parents).to be_empty
  end

  it "states the bodies a joint reference names as the organizations the " \
     "unit is a committee of" do
    joint = unit_of(units, "CEN/CLC/ETSI/JWG eAcc")
    expect(joint.parents.map do |parent|
      [parent.organization.abbreviation, parent.organization.ref]
    end).to eq([["CEN", "https://relaton.org/orgs/cen"],
                ["CLC", "https://relaton.org/orgs/clc"],
                ["ETSI", "https://relaton.org/orgs/etsi"]])
    expect(joint.parents.map(&:unit)).to all(be_nil)
    expect(unit_of(units, "CEN/CLC/JTC 5").parents.map do |parent|
      parent.organization.abbreviation
    end).to eq(%w[CEN CLC])
    expect(unit_of(units, "ASD/MAT").parents).to be_empty
  end

  it "reads the scope, the secretariat and the CCMC programme manager from " \
     "the record page" do
    expect(tc.scope.map { |scope| [scope.language, scope.text] })
      .to eq([["en", SCOPE_TEXT]])
    secretariat = tc.secretariats.first
    expect(secretariat.organization.abbreviation).to eq("BSI")
    expect(secretariat.organization.ref)
      .to eq("https://relaton.org/orgs/cen/3578")
    expect(secretariat.valid).to be_nil
    expect(tc.posts.map { |post| [post.role, post.holder.name] })
      .to eq([["manager", "Karagianni Pavlina"]])
  end

  it "names every page a body was read from, with its digest" do
    expect(tc.sources.map { |source| [source.feed, source.sha256] }).to eq(
      [["cen-apex-register", Digest::SHA256.hexdigest(feed(CEN_REGISTER))],
       ["cen-apex-record", Digest::SHA256.hexdigest(feed(CEN_RECORD))]],
    )
    expect(unit_of(units, "CEN/TC 250/WG 5").sources.map(&:feed))
      .to eq(["cen-apex-structure"])
    expect(unit_of(units, "CEN/TC 382").sources.map(&:feed))
      .to eq(["cen-apex-register-disbanded"])
  end

  it "states a disbanded body replaced where its note names a successor, " \
     "dated by the date the note carries" do
    body = unit_of(units, "ASD/MAT")
    expect(statuses_of(body)).to eq(["replaced"])
    expect([body.status.first.certainty, body.status.first.valid.from])
      .to eq(["stated", "2011-05-06"])
  end

  it "states the event of a disbandment with the decision the note cites, " \
     "the board that took it and the successor the note names" do
    event = unit_of(units, "ASD/MAT").events.first
    expect([event.type, event.date, event.certainty])
      .to eq(["replacement", "2011-05-06", "stated"])
    expect([event.decided_by.abbreviation, event.decided_by.name])
      .to eq(["BT", "CEN Technical Board"])
    expect(event.decision.identifier).to eq("BT C131/2010")
    expect(references_of(event.successors)).to eq([["ASD-STAN TC", nil]])
    expect(event.predecessors).to be_empty
  end

  it "states a disbanded body concluded where its note names no successor" do
    body = unit_of(units, "CEN/TC 1")
    event = body.events.first
    expect(statuses_of(body)).to eq(["concluded"])
    expect([body.status.first.certainty, body.status.first.valid])
      .to eq(["stated", nil])
    expect([event.type, event.date, event.decided_by, event.decision,
            event.successors, event.predecessors, event.certainty])
      .to eq(["conclusion", nil, nil, nil, [], [], "stated"])
  end

  it "keeps a note that cites no decision whole as the decision text" do
    event = unit_of(units, "CEN/TC 382").events.first
    expect([event.type, event.date, event.decided_by, event.decision.ref])
      .to eq(["replacement", "2019-02-13", nil, nil])
    expect(event.decision.identifier).to eq(
      "2019-02-13: TC 382 disbanded - WI transferred to CEN/TC 248",
    )
    expect(references_of(event.successors))
      .to eq([["CEN/TC 248", "https://relaton.org/units/cen/6229"]])
  end

  it "leaves a note that carries no date undated, and states the decision " \
     "it cites" do
    body = unit_of(units, "CEN/TC 258")
    event = body.events.first
    expect([body.status.first.valid, event.date]).to eq([nil, nil])
    expect([event.decided_by.abbreviation, event.decision.identifier])
      .to eq(["BT", "BT C085/2016"])
    expect(event.successors.map(&:ref))
      .to eq(["https://relaton.org/units/cen/6187"])
  end

  it "leaves a successor the reading does not state as the note writes it" do
    successor = unit_of(units, "ECISS/TC 9").events.first.successors.first
    expect([successor.scheme, successor.notation, successor.ref])
      .to eq(["cen-reference", "ECISS/TC 100", nil])
  end

  it "gives the successor the predecessor its record states, dated and " \
     "decided as the predecessor's note states" do
    event = unit_of(units, "CEN/TC 248").events.first
    expect([event.type, event.date, event.certainty])
      .to eq(["replacement", "2019-02-13", "stated"])
    expect(references_of(event.predecessors))
      .to eq([["CEN/TC 382", "https://relaton.org/units/cen/637692"]])
    expect(event.decision.identifier).to eq(
      "2019-02-13: TC 382 disbanded - WI transferred to CEN/TC 248",
    )
    predecessors = unit_of(units, "CEN/TC 131").events.first.predecessors
    expect(predecessors.map(&:notation)).to eq(["CEN/TC 47"])
  end

  it "reports the kind of a body the kinds scheme holds no CEN term for, and " \
     "sets no shared kind for it" do
    body = unit_of(units, "CEN/SS C20")
    expect([body.kind.concept, body.kind.shared, body.kind.duration])
      .to eq(["SS", nil, nil])
    expect(body.diagnostics.map(&:to_s).first).to eq(
      "#{body.id} kind.concept: kinds v4 (relaton/org/schemes/kinds.yaml): " \
      "cen has no shared value for \"SS\" at #{body.id}",
    )
  end

  it "reports the kind of the two bodies the kinds scheme holds no CEN term " \
     "for, and nothing on any other record" do
    reporting = units.select { |unit| unit.diagnostics.any? }
    expect(reporting.map do |unit|
      [unit.identifiers.first.notation, unit.kind.concept, unit.kind.shared]
    end).to eq([["CEN/SS C20", "SS", nil], ["ASD/MAT", "MAT", nil]])
  end

  describe "a snapshot read against the previous one" do
    let(:previous) do
      parse(register: CEN_PREVIOUS, at: CEN_EARLIER, disbanded: nil)
    end
    let(:snapshot) { parse(previous: previous) }

    it "states one record for each body of the two readings" do
      expect(snapshot.length).to eq(16)
    end

    it "concludes a body the reading no longer states, with the certainty " \
       "of the inference" do
      concluded = unit_of(snapshot, "CEN/TC 180")
      event = concluded.events.last
      expect(event.type).to eq("conclusion")
      expect(event.date).to eq(CEN_AT)
      expect(event.certainty).to eq("inferred")
      expect(event.decision.identifier).to eq(
        "previous sha256:#{Digest::SHA256.hexdigest(feed(CEN_PREVIOUS))}; " \
        "current sha256:#{Digest::SHA256.hexdigest(feed(CEN_REGISTER))}",
      )
      expect(concluded.sources.map(&:at)).to eq([CEN_EARLIER, CEN_AT])
    end

    it "keeps the status the previous record held and adds the one the " \
       "reading states" do
      body = unit_of(snapshot, "CEN/TC 1")
      expect(statuses_of(body)).to eq(%w[active concluded])
      expect(body.status.map(&:certainty)).to eq(%w[stated stated])
      expect(body.status.map { |assignment| assignment.source.at })
        .to eq([CEN_EARLIER, CEN_AT])
      expect(body.events.map(&:type)).to eq(["conclusion"])
    end

    it "adds nothing to a body the reading states as the previous one did" do
      unchanged = unit_of(snapshot, "CEN/TC 250")
      expect(unchanged.events).to be_empty
      expect(statuses_of(unchanged)).to eq(["active"])
    end

    it "concludes a body once, across the readings that keep missing it" do
      again = parse(at: "2026-12-07", previous: snapshot)
      concluded = unit_of(again, "CEN/TC 180")
      expect(concluded.events.map(&:type)).to eq(["conclusion"])
      expect(statuses_of(concluded)).to eq(%w[active concluded])
      expect(concluded.sources.map(&:at)).to eq([CEN_EARLIER, CEN_AT])
    end

    it "adds nothing to a record the register states replaced, across a " \
       "reading that no longer states the body" do
      again = parse(at: "2026-12-07", disbanded: nil, previous: snapshot)
      replaced = unit_of(again, "ASD/MAT")
      expect(statuses_of(replaced)).to eq(["replaced"])
      expect(replaced.events.map(&:type)).to eq(["replacement"])
      expect(replaced.sources.map(&:at)).to eq([CEN_AT])
    end

    it "states the predecessor of a successor once, across the readings " \
       "that state it" do
      again = parse(at: "2026-12-07", previous: snapshot)
      predecessors = unit_of(again, "CEN/TC 248").events.flat_map do |event|
        event.predecessors.map(&:notation)
      end
      expect(predecessors).to eq(["CEN/TC 382"])
    end
  end

  describe "the register it writes" do
    it "writes one YAML file per unit, named by the FSP_ORG_ID the register " \
       "addresses it by, that reads back as the record" do
      Dir.mktmpdir do |dir|
        paths = described_class.write(units, dir)
        expect(paths.map { |path| File.basename(path) }).to eq(
          %w[855949.yaml 887985.yaml 982066.yaml 6113.yaml 6187.yaml
             6229.yaml 6231.yaml 399170.yaml 5985.yaml 6031.yaml 6239.yaml
             637692.yaml 6349.yaml 6455.yaml 954086.yaml],
        )
        read = Relaton::Org::Unit.from_yaml(File.read(paths.first))
        expect(read.to_yaml)
          .to eq(unit_of(units, "CEN/CLC/ETSI/JWG eAcc").to_yaml)
      end
    end
  end

  describe "the CENELEC register" do
    def parse_clc(register: CLC_REGISTER, disbanded: CLC_DISBANDED,
                  previous: [])
      Relaton::Org::Parsers::Cen.parse(
        feed(register),
        at: CLC_AT,
        body: "clc",
        disbanded: disbanded && feed(disbanded),
        records: { "1257145" => feed(CLC_RECORD) },
        structures: { "1257145" => feed(CLC_STRUCTURE) },
        previous: previous,
      )
    end

    let(:units) { parse_clc }
    let(:tc) { unit_of(units, "CLC/TC 2") }

    it "states one record per body the register reads, and none for the " \
       "joint body the CEN register states" do
      expect(units.length).to eq(13)
      expect(units.map(&:id).uniq.length).to eq(13)
      expect(units.map(&:id)).to eq(
        %w[1257357 1258143 1257901 1257145 1258773 1927073 2016381 1257329
           1257369 1257303 1258761 1259669 1259681]
          .map { |id| "https://relaton.org/units/clc/#{id}" },
      )
    end

    it "reads the kind of each body from the grammar of its reference, as " \
       "the register's pages state the words" do
      expect(units.map do |unit|
        [unit.identifiers.first.notation, unit.kind.concept, unit.kind.shared,
         unit.kind.duration]
      end).to eq(
        [
          ["CLC/BTTF 69-3", "BTTF", nil, nil],
          ["CLC/SR 1", "Reporting Secretariat", "reportership", "time-bound"],
          ["CLC/SR 10", "Reporting Secretariat", "reportership", "time-bound"],
          ["CLC/TC 2", "Technical Committee", "technical-committee",
           "standing"],
          ["CLC/SC 9XA", "Subcommittee", "subcommittee", "standing"],
          ["CLC/WS SGRM", "Workshop", "workshop", "time-bound"],
          ["CLC/ETSI/JWG DD", "Joint Working Group (JWG)", "working-group",
           "time-bound"],
          ["CLC/BTTF 64-1", "BTTF", nil, nil],
          ["CLC/BTWG 49-1", "BTWG", nil, nil],
          ["CLC/BTTF 61-7", "BTTF", nil, nil],
          ["CLC/TC 10", "Technical Committee", "technical-committee",
           "standing"],
          ["CLC/TC 2/WG 01", "Working Group", "working-group", "time-bound"],
          ["CLC/TC 2/WG 02", "Working Group", "working-group", "time-bound"],
        ],
      )
    end

    it "resolves every word of the reference grammar through the kinds " \
       "scheme" do
      Relaton::Org::Parsers::Cen::REGISTERS["clc"][:terms].each_value do |term|
        expect(Relaton::Org::Schemes.known?(:kinds, "clc", term)).to be(true)
      end
    end

    it "keeps the reference whole as the canonical identifier, with the " \
       "FSP_ORG_ID beside it" do
      expect(tc.identifiers.map do |identifier|
        [identifier.scheme, identifier.notation, identifier.canonical]
      end).to eq(
        [["clc-reference", "CLC/TC 2", true], ["clc-org-id", "1257145", nil]],
      )
    end

    it "names a body in English as the register does, and reads the scope, " \
       "the secretariat and the CCMC programme manager from the record page" do
      expect(tc.names.map { |name| [name.language, name.text] })
        .to eq([["en", "Rotating machinery"]])
      expect(tc.scope.map { |scope| [scope.language, scope.text] })
        .to eq([["en", CLC_SCOPE_TEXT]])
      secretariat = tc.secretariats.first
      expect(secretariat.organization.abbreviation).to eq("CEI")
      expect(secretariat.organization.ref)
        .to eq("https://relaton.org/orgs/cen/4617")
      expect(tc.posts.map { |post| [post.role, post.holder.name] })
        .to eq([["manager", "Pestarino Costanza"]])
    end

    it "states a body the active view lists active, with where it was read" do
      assignment = tc.status.first
      expect(assignment.status).to eq("active")
      expect([assignment.certainty, assignment.valid]).to eq(["stated", nil])
      expect([assignment.source.feed, assignment.source.at]).to eq(
        ["clc-apex-register", CLC_AT],
      )
    end

    it "states the bodies a joint reference names as the organizations the " \
       "unit is a committee of, and the working groups the structure page " \
       "states under the committee" do
      joint = unit_of(units, "CLC/ETSI/JWG DD")
      expect(joint.parents.map do |parent|
        [parent.organization.abbreviation, parent.organization.ref]
      end).to eq([["CLC", "https://relaton.org/orgs/clc"],
                  ["ETSI", "https://relaton.org/orgs/etsi"]])
      child = unit_of(units, "CLC/TC 2/WG 01")
      expect(child.parents.map { |parent| parent.unit.ref })
        .to eq(["https://relaton.org/units/clc/1257145"])
      expect(tc.parents).to be_empty
    end

    it "names every page a body was read from, with its digest" do
      expect(tc.sources.map { |source| [source.feed, source.sha256] }).to eq(
        [["clc-apex-register", Digest::SHA256.hexdigest(feed(CLC_REGISTER))],
         ["clc-apex-record", Digest::SHA256.hexdigest(feed(CLC_RECORD))]],
      )
      expect(unit_of(units, "CLC/TC 2/WG 01").sources.map(&:feed))
        .to eq(["clc-apex-structure"])
      expect(unit_of(units, "CLC/TC 10").sources.map(&:feed))
        .to eq(["clc-apex-register-disbanded"])
    end

    it "states a disbanded body replaced where its note names a successor, " \
       "dated and decided as the note states, whether the reading holds the " \
       "successor or not" do
      linked = unit_of(units, "CLC/TC 10")
      expect(statuses_of(linked)).to eq(["replaced"])
      expect([linked.status.first.valid.from, linked.status.first.certainty])
        .to eq(["2015-06-16", "stated"])
      event = linked.events.first
      expect([event.type, event.date, event.certainty])
        .to eq(["replacement", "2015-06-16", "stated"])
      expect([event.decided_by.abbreviation, event.decided_by.name])
        .to eq(["BT", "CENELEC Technical Board"])
      expect(event.decision.identifier).to eq("D150/052")
      expect(references_of(event.successors)).to eq(
        [["CLC/SR 10", "https://relaton.org/units/clc/1257901"]],
      )

      unheld = unit_of(units, "CLC/BTTF 64-1")
      expect(statuses_of(unheld)).to eq(["replaced"])
      expect(unheld.events.first.decision.identifier).to eq("D102/120")
      expect(references_of(unheld.events.first.successors)).to eq(
        [["CLC/TC 96", nil]],
      )
    end

    it "gives the successor the predecessor its record states, dated and " \
       "decided as the predecessor's note states" do
      event = unit_of(units, "CLC/SR 10").events.first
      expect([event.type, event.date, event.certainty])
        .to eq(["replacement", "2015-06-16", "stated"])
      expect(event.decision.identifier).to eq("D150/052")
      expect(references_of(event.predecessors)).to eq(
        [["CLC/TC 10", "https://relaton.org/units/clc/1258761"]],
      )
    end

    it "states a disbanded body concluded where its note names no successor " \
       "the reference grammar states, and holds the note whole as the " \
       "decision text" do
      body = unit_of(units, "CLC/BTTF 61-7")
      expect(statuses_of(body)).to eq(["concluded"])
      event = body.events.first
      expect([event.type, event.date, event.decided_by])
        .to eq(["conclusion", nil, nil])
      expect(event.decision.identifier).to eq("Replaced by SC 46XA")
      expect(event.successors).to be_empty

      unnoted = unit_of(units, "CLC/BTWG 49-1")
      expect(statuses_of(unnoted)).to eq(["concluded"])
      expect(unnoted.events.first.decision).to be_nil
    end

    it "reports the kind of the bodies the register states no word for, and " \
       "nothing on any other record" do
      reporting = units.select { |unit| unit.diagnostics.any? }
      expect(reporting.map { |unit| unit.identifiers.first.notation })
        .to eq(["CLC/BTTF 69-3", "CLC/BTTF 64-1", "CLC/BTWG 49-1",
                "CLC/BTTF 61-7"])
      expect(reporting.first.kind.shared).to be_nil
      expect(reporting.first.diagnostics.map(&:to_s).first).to eq(
        "#{reporting.first.id} kind.concept: kinds v3 " \
        "(relaton/org/schemes/kinds.yaml): clc has no shared value for " \
        "\"BTTF\" at #{reporting.first.id}",
      )
    end

    it "takes none of the previous records of the other register, and " \
       "concludes none of them" do
      cen = unit_of(parse, "CEN/TC 250")
      clc = parse_clc(previous: parse)
      expect(clc.map(&:id)).not_to include(cen.id)
      expect(cen.events).to be_empty
      expect(statuses_of(cen)).to eq(["active"])
    end

    it "writes one YAML file per unit, named by the FSP_ORG_ID the register " \
       "addresses it by, that reads back as the record" do
      Dir.mktmpdir do |dir|
        paths = Relaton::Org::Parsers::Cen.write(units, dir)
        expect(paths.map { |path| File.basename(path) }).to eq(
          %w[1257357.yaml 1258143.yaml 1257901.yaml 1257145.yaml 1258773.yaml
             1927073.yaml 2016381.yaml 1257329.yaml 1257369.yaml 1257303.yaml
             1258761.yaml 1259669.yaml 1259681.yaml],
        )
        read = Relaton::Org::Unit.from_yaml(File.read(paths.first))
        expect(read.to_yaml)
          .to eq(unit_of(units, "CLC/BTTF 69-3").to_yaml)
      end
    end
  end
end
