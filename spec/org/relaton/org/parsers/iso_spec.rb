require "digest"
require "json"
require "tmpdir"

# The feed of 2026-12-05 (relaton/org-units-research iso.md section 1), cut to
# whole records that cover every shape it holds: a technical committee with the
# subcommittees under it, a joint technical committee and one of its
# subcommittees, an IEC-led joint technical committee and the joint
# subcommittee under it, a suspended technical committee, a project committee
# and a joint systems committee, in the order the feed states them.
#
# The previous snapshot is the same feed with ISO/TC 18 stated Active and with
# ISO/TC 11 still in it. The feed holds no dissolved unit and dates no change of
# status, so the two facts the snapshot rule needs are stated on its records.
CURRENT = "fixtures/iso-technical-committees.jsonl".freeze
PREVIOUS = "fixtures/iso-technical-committees-previous.jsonl".freeze
AT = "2026-12-05".freeze
EARLIER = "2026-11-05".freeze

describe Relaton::Org::Parsers::Iso do
  let(:content) { feed(CURRENT) }
  let(:units) { described_class.parse(content, at: AT) }
  let(:tc) { unit_of(units, "ISO/TC 202") }

  it "states one record per record of the feed" do
    expect(units.length).to eq(9)
    expect(units.map(&:id).uniq.length).to eq(9)
  end

  it "gives each unit the register URI of the number ISO gives it" do
    expect(units.map(&:id)).to eq(
      %w[10320021 10138914 12010875 45020 45072 562919 46474 54674 54686]
        .map { |number| "https://relaton.org/units/iso/#{number}" },
    )
  end

  it "reads the kind of each unit from the grammar of its reference" do
    expect(units.map do |unit|
      [unit.identifiers.first.notation, unit.kind.concept, unit.kind.shared,
       unit.kind.duration]
    end).to eq(
      [
        ["IEC/ISO JSyC BDC", "Joint systems committee", "systems-committee",
         "standing"],
        ["IEC/ISO JTC 3", "Joint technical committee",
         "joint-technical-committee", "standing"],
        ["IEC/ISO JTC 3/JSC 3A", "Joint subcommittee", "joint-subcommittee",
         "standing"],
        ["ISO/IEC JTC 1", "Joint technical committee",
         "joint-technical-committee", "standing"],
        ["ISO/IEC JTC 1/SC 6", "Subcommittee", "subcommittee", "standing"],
        ["ISO/PC 245", "Project committee", "project-committee", "time-bound"],
        ["ISO/TC 18", "Technical committee", "technical-committee",
         "standing"],
        ["ISO/TC 202", "Technical committee", "technical-committee",
         "standing"],
        ["ISO/TC 202/SC 2", "Subcommittee", "subcommittee", "standing"],
      ],
    )
  end

  it "resolves every word of the reference grammar through the kinds scheme" do
    Relaton::Org::Parsers::Iso::Record::TERMS.each_value do |term|
      expect(Relaton::Org::Schemes.known?(:kinds, "iso", term)).to be(true)
    end
  end

  it "keeps the reference whole as the canonical identifier, with the " \
     "number beside it" do
    expect(tc.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq(
      [["iso-reference", "ISO/TC 202", true], ["iso-id", "54674", nil]],
    )
  end

  it "names a unit in English and in French as the feed does" do
    expect(tc.names.map { |name| [name.language, name.text] }).to eq(
      [["en", "Microbeam analysis"], ["fr", "Analyse par microfaisceaux"]],
    )
  end

  it "states the unit the feed states a subcommittee is under" do
    sc = unit_of(units, "ISO/TC 202/SC 2")
    expect(sc.parents.map { |parent| parent.unit.ref })
      .to eq(["https://relaton.org/units/iso/54674"])
    expect(sc.parents.map(&:organization)).to all(be_nil)
    expect(tc.parents).to be_empty
  end

  it "states a joint technical committee as one record with two " \
     "organizations as its parents" do
    jtc = unit_of(units, "ISO/IEC JTC 1")
    expect(jtc.parents.map(&:organization).map do |organization|
      [organization.abbreviation, organization.ref]
    end).to eq([["ISO", "https://relaton.org/orgs/iso"],
                ["IEC", "https://relaton.org/orgs/iec"]])
    expect(jtc.parents.map(&:unit)).to all(be_nil)
  end

  it "states the status the feed states, with where it was read" do
    assignment = unit_of(units, "ISO/TC 18").status.first
    expect(assignment.status).to eq("suspended")
    expect(assignment.certainty).to eq("stated")
    expect(assignment.valid).to be_nil
    expect([assignment.source.feed, assignment.source.at]).to eq(
      ["iso-open-data", AT],
    )
  end

  it "holds the P-members and the O-members as memberships of their role" do
    roles = tc.members.group_by(&:role)
    expect(roles.transform_values(&:length)).to eq("p-member" => 10,
                                                   "o-member" => 12)
    expect(tc.members.first.member.abbreviation).to eq("DIN")
    expect(tc.members.first.member.ref)
      .to eq("https://relaton.org/orgs/iso/1511")
    expect(tc.members.last.role).to eq("o-member")
  end

  it "holds the secretariat as the national body that holds it, for as long " \
     "as the feed states" do
    secretariat = tc.secretariats.first
    expect(secretariat.organization.abbreviation).to eq("SAC")
    expect(secretariat.organization.ref)
      .to eq("https://relaton.org/orgs/iso/1635")
    expect(secretariat.valid).to be_nil
  end

  it "holds a committee liaison by the reference the feed states and an " \
     "organization liaison by the short form it prints" do
    expect(tc.liaisons.map do |liaison|
      [liaison.type, liaison.target.ref, liaison.target.scheme,
       liaison.target.notation]
    end).to eq(
      [
        ["committee", "https://relaton.org/units/iso/46366", "iso-reference",
         "ISO/TC 17/SC 7"],
        ["committee", "https://relaton.org/units/iso/54618", "iso-reference",
         "ISO/TC 201"],
        ["committee", "https://relaton.org/units/iso/381983", "iso-reference",
         "ISO/TC 229"],
        ["organizational", "https://relaton.org/orgs/iso/9286", nil, "VAMAS"],
        ["organizational", "https://relaton.org/orgs/iso/9358", nil, "EMAS"],
      ],
    )
  end

  it "states a committee liaison whose reference the feed does not state by " \
     "the unit alone" do
    unstated = unit_of(units, "ISO/IEC JTC 1").liaisons.reject do |liaison|
      liaison.target.notation
    end
    expect(unstated.length).to eq(5)
    expect(unstated.map(&:type)).to all(eq("committee"))
    expect(unstated.first.target.ref)
      .to eq("https://relaton.org/units/iso/55134")
  end

  it "dates the formation of a unit as the feed dates it" do
    expect(units.map do |unit|
      event = unit.events.first
      [unit.identifiers.first.notation, event.type, event.date,
       event.certainty, event.date_certainty]
    end).to eq(
      [
        ["IEC/ISO JSyC BDC", "formation", "2024-04-16", "stated", "stated"],
        ["IEC/ISO JTC 3", "formation", "2024-01-10", "stated", "stated"],
        ["IEC/ISO JTC 3/JSC 3A", "formation", "2026-07-29", "stated", "stated"],
        ["ISO/IEC JTC 1", "formation", "1987-01-01", "stated", "stated"],
        ["ISO/IEC JTC 1/SC 6", "formation", "1988-01-12", "stated", "stated"],
        ["ISO/PC 245", "formation", "2008-05-27", "stated", "stated"],
        ["ISO/TC 18", "formation", "1947-01-01", "stated", "stated"],
        ["ISO/TC 202", "formation", "1991-01-01", "stated", "stated"],
        ["ISO/TC 202/SC 2", "formation", "1993-03-17", "stated", "stated"],
      ],
    )
  end

  it "stamps every record with the model version and the provenance of the " \
     "run" do
    expect(units.map(&:schema_version)).to all(eq("1.0.0"))
    generated = units.map(&:generated_by)
    expect(generated.map(&:relaton)).to all(eq(Relaton::VERSION))
    expect(generated.map(&:parser))
      .to all(eq("Relaton::Org::Parsers::Iso"))
    expect(generated.map(&:at)).to all(eq(AT))
  end

  it "reads the facts of every record from the feed, named with its digest" do
    digest = Digest::SHA256.hexdigest(content)
    expect(units.map { |unit| unit.sources.map(&:sha256) })
      .to all(eq([digest]))
    expect(units.map { |unit| unit.sources.map(&:at) }).to all(eq([AT]))
  end

  it "reports nothing on any record, because the schemes hold all it states" do
    expect(units.flat_map(&:diagnostics)).to be_empty
  end

  it "carries a value no scheme knows and reports it, instead of dropping it" do
    row = JSON.parse(feed(CURRENT).lines.first)
    row["status"] = "Dissolved"
    unit = described_class.parse(JSON.generate(row), at: AT).first
    expect(unit.status.first.status).to eq("Dissolved")
    expect(unit.diagnostics.map(&:to_s)).to eq(
      ["#{unit.id} status[0]: \"Dissolved\" is not a shared value of " \
       "status v2"],
    )
  end

  describe "a snapshot read against the previous one" do
    let(:previous) { described_class.parse(feed(PREVIOUS), at: EARLIER) }
    let(:snapshot) do
      described_class.parse(content, at: AT, previous: previous)
    end

    it "states one record for each unit of the two snapshots" do
      expect(snapshot.length).to eq(10)
    end

    it "concludes a unit the snapshot no longer states, with the certainty " \
       "of the inference" do
      concluded = unit_of(snapshot, "ISO/TC 11")
      event = concluded.events.last
      expect(event.type).to eq("conclusion")
      expect(event.date).to eq(AT)
      expect(event.certainty).to eq("inferred")
      expect(event.decision.identifier).to eq(
        "previous sha256:#{Digest::SHA256.hexdigest(feed(PREVIOUS))}; " \
        "current sha256:#{Digest::SHA256.hexdigest(content)}",
      )
      expect(concluded.sources.map(&:at)).to eq([EARLIER, AT])
    end

    it "keeps the last status the previous record held and adds the one the " \
       "pair of snapshots infers" do
      concluded = unit_of(snapshot, "ISO/TC 11")
      expect(statuses_of(concluded)).to eq(%w[active concluded])
      expect(concluded.status.first.certainty).to eq("stated")
      expect(concluded.status.first.source.at).to eq(EARLIER)
      expect(concluded.status.last.certainty).to eq("inferred")
      expect(concluded.status.last.valid.from).to eq(AT)
    end

    it "closes the assignment in force at the snapshot date, so no two " \
       "assignments overlap and the date query answers the conclusion" do
      concluded = unit_of(snapshot, "ISO/TC 11")
      expect(concluded.status.map do |assignment|
        [assignment.status, assignment.valid&.from, assignment.valid&.to]
      end).to eq([["active", nil, AT], ["concluded", AT, nil]])

      in_register_dir("iso-tc-11" => concluded.to_yaml) do |dir|
        query = Relaton::Org::Query.new(Relaton::Org::Index.load(dir))
        expect(query.at("ISO/TC 11", "2026-12-06").status.status)
          .to eq("concluded")
        expect(query.at("ISO/TC 11", "2026-12-06").status.certainty)
          .to eq("inferred")
        expect(query.at("ISO/TC 11", "2026-12-04").status.status)
          .to eq("active")
      end
    end

    it "dates the events a snapshot states by the snapshot, and says their " \
       "date is inferred" do
      concluded = unit_of(snapshot, "ISO/TC 11")
      expect([concluded.events.last.date_certainty,
              concluded.events.last.certainty]).to eq(%w[inferred inferred])
      suspended = unit_of(snapshot, "ISO/TC 18")
      expect([suspended.events.last.date_certainty,
              suspended.events.last.certainty]).to eq(%w[inferred stated])
    end

    it "keeps what the previous record held of a concluded unit" do
      concluded = unit_of(snapshot, "ISO/TC 11")
      expect(concluded.names.map(&:text))
        .to include("Boilers and pressure vessels")
      expect(concluded.members.length).to eq(47)
      expect(concluded.events.first.type).to eq("formation")
    end

    it "states the event of a status the snapshot states differently" do
      suspended = unit_of(snapshot, "ISO/TC 18")
      event = suspended.events.last
      expect(event.type).to eq("suspension")
      expect(event.date).to eq(AT)
      expect(event.certainty).to eq("stated")
      expect(statuses_of(suspended)).to eq(%w[active suspended])
      expect(suspended.sources.map(&:at)).to eq([AT])
    end

    it "adds nothing to a unit the snapshot states as the previous one did" do
      unchanged = unit_of(snapshot, "ISO/IEC JTC 1")
      expect(unchanged.events.map(&:type)).to eq(["formation"])
      expect(statuses_of(unchanged)).to eq(["active"])
    end

    it "concludes a unit once, across the snapshots that keep missing it" do
      at = "2026-12-06"
      again = described_class.parse(content, at: at, previous: snapshot)
      concluded = unit_of(again, "ISO/TC 11")
      expect(concluded.events.map(&:type)).to eq(%w[formation conclusion])
      expect(statuses_of(concluded)).to eq(%w[active concluded])
      expect(concluded.sources.map(&:at)).to eq([EARLIER, AT])
    end

    it "reports nothing on any record of the two snapshots" do
      expect(snapshot.flat_map(&:diagnostics)).to be_empty
    end
  end

  describe "the register it writes" do
    it "writes one YAML file per unit, named by the number ISO gives it, " \
       "that reads back as the record" do
      Dir.mktmpdir do |dir|
        paths = described_class.write(units, dir)
        expect(paths.map { |path| File.basename(path) }).to eq(
          %w[10320021.yaml 10138914.yaml 12010875.yaml 45020.yaml 45072.yaml
             562919.yaml 46474.yaml 54674.yaml 54686.yaml],
        )
        read = Relaton::Org::Unit.from_yaml(File.read(paths.first))
        expect(read.to_yaml).to eq(unit_of(units, "IEC/ISO JSyC BDC").to_yaml)
      end
    end
  end
end
