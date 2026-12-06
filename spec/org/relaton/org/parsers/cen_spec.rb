require "digest"
require "tmpdir"

# The register of technical bodies on 2026-12-06
# (relaton/org-units-research cen.md section 1 and section 4), cut to the rows
# that cover every shape its pages hold. The active view states six bodies: a
# technical committee, a joint technical committee, a body of the kind the
# research leaves not established, and three technical committees a disbanded
# note names as successors. The disbanded view states six: the model case of
# the issue, with a dated note, a successor and a decision of the Technical
# Board; a body whose note carries a date and a successor and no decision; one
# whose note cites a decision and names a successor and carries no date; one
# whose successor the register does not state; and one the register states
# Disbanded with no note at all. The record page states the scope, the
# secretariat and the CCMC programme manager of the technical committee, and its
# structure page the subcommittee and the working group under it.
#
# The previous snapshot is the same active view with CEN/TC 1 still in it and
# with CEN/TC 180 still active. The register dates no removal from the active
# view, so the fact the snapshot rule needs is stated on those records.
REGISTER = "fixtures/cen-register.html".freeze
PREVIOUS = "fixtures/cen-register-previous.html".freeze
DISBANDED = "fixtures/cen-register-disbanded.html".freeze
RECORD = "fixtures/cen-record-6231.html".freeze
STRUCTURE = "fixtures/cen-structure-6231.html".freeze
AT = "2026-12-06".freeze
EARLIER = "2026-11-06".freeze

SCOPE_TEXT = "Standardization of structural and geotechnical design rules " \
             "for building and civil engineering works taking into account " \
             "the relationship between design rules and the assumptions to " \
             "be made for materials, execution and control.".freeze

def page(path)
  File.read(path, encoding: "UTF-8")
end

def unit_of(units, reference)
  units.find do |unit|
    unit.identifiers.any? { |identifier| identifier.notation == reference }
  end
end

def statuses_of(unit)
  unit.status.map(&:status)
end

def references_of(refs)
  refs.map { |ref| [ref.notation, ref.ref] }
end

def parse(register: REGISTER, at: AT, disbanded: DISBANDED, previous: [])
  Relaton::Org::Parsers::Cen.parse(
    page(register),
    at: at,
    disbanded: disbanded && page(disbanded),
    records: { "6231" => page(RECORD) },
    structures: { "6231" => page(STRUCTURE) },
    previous: previous,
  )
end

describe Relaton::Org::Parsers::Cen do
  let(:units) { parse }
  let(:tc) { unit_of(units, "CEN/TC 250") }

  it "states one record per body the pages state" do
    expect(units.length).to eq(14)
    expect(units.map(&:id).uniq.length).to eq(14)
  end

  it "gives each unit the register URI of the FSP_ORG_ID the register " \
     "addresses it by" do
    expect(units.map(&:id)).to eq(
      %w[887985 982066 6113 6187 6229 6231 399170 5985 6031 6239 637692 6349
         6455 954086].map { |id| "https://relaton.org/units/cen/#{id}" },
    )
  end

  it "reads the kind of each body from the grammar of its reference" do
    expect(units.map do |unit|
      [unit.identifiers.first.notation, unit.kind.concept, unit.kind.shared,
       unit.kind.duration]
    end).to eq(
      [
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
    Relaton::Org::Parsers::Cen::Record::TERMS.each_value do |term|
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
      ["cen-apex-register", AT],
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
      [["cen-apex-register", Digest::SHA256.hexdigest(page(REGISTER))],
       ["cen-apex-record", Digest::SHA256.hexdigest(page(RECORD))]],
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
      "#{body.id} kind.concept: kinds v2 (relaton/org/schemes/kinds.yaml): " \
      "cen has no shared value for \"SS\" at #{body.id}",
    )
  end

  it "reports nothing on any record whose kind the scheme holds" do
    reported = ["CEN/SS C20", "ASD/MAT"]
    expect(units.reject do |unit|
      reported.include?(unit.identifiers.first.notation)
    end.flat_map(&:diagnostics)).to be_empty
  end

  describe "a snapshot read against the previous one" do
    let(:previous) { parse(register: PREVIOUS, at: EARLIER, disbanded: nil) }
    let(:snapshot) { parse(previous: previous) }

    it "states one record for each body of the two readings" do
      expect(snapshot.length).to eq(15)
    end

    it "concludes a body the reading no longer states, with the certainty " \
       "of the inference" do
      concluded = unit_of(snapshot, "CEN/TC 180")
      event = concluded.events.last
      expect(event.type).to eq("conclusion")
      expect(event.date).to eq(AT)
      expect(event.certainty).to eq("inferred")
      expect(event.decision.identifier).to eq(
        "previous sha256:#{Digest::SHA256.hexdigest(page(PREVIOUS))}; " \
        "current sha256:#{Digest::SHA256.hexdigest(page(REGISTER))}",
      )
      expect(concluded.sources.map(&:at)).to eq([EARLIER, AT])
    end

    it "keeps the status the previous record held and adds the one the " \
       "reading states" do
      body = unit_of(snapshot, "CEN/TC 1")
      expect(statuses_of(body)).to eq(%w[active concluded])
      expect(body.status.map(&:certainty)).to eq(%w[stated stated])
      expect(body.status.map { |assignment| assignment.source.at })
        .to eq([EARLIER, AT])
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
      expect(concluded.sources.map(&:at)).to eq([EARLIER, AT])
    end

    it "adds nothing to a record the register states replaced, across a " \
       "reading that no longer states the body" do
      again = parse(at: "2026-12-07", disbanded: nil, previous: snapshot)
      replaced = unit_of(again, "ASD/MAT")
      expect(statuses_of(replaced)).to eq(["replaced"])
      expect(replaced.events.map(&:type)).to eq(["replacement"])
      expect(replaced.sources.map(&:at)).to eq([AT])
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
          %w[887985.yaml 982066.yaml 6113.yaml 6187.yaml 6229.yaml 6231.yaml
             399170.yaml 5985.yaml 6031.yaml 6239.yaml 637692.yaml 6349.yaml
             6455.yaml 954086.yaml],
        )
        read = Relaton::Org::Unit.from_yaml(File.read(paths.first))
        expect(read.to_yaml)
          .to eq(unit_of(units, "CEN/CLC/JTC 5").to_yaml)
      end
    end
  end
end
