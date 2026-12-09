require "digest"
require "json"
require "tmpdir"

# The rows of the IEC list of committees as the page stated them, transcribed
# into the form the parser reads: a JSON array of one object per body, with the
# reference as the page prints it, the body it is under as the ordering key of
# its row states it, the title, the internal identifier (FSP_ORG_ID) its
# dashboard link carries, and the status and the remark where the row is one of
# the disbanded table.
#
# The live page answers a WAF challenge (HTTP 202, x-amzn-waf-action:
# challenge), so it cannot be read as data from this network. The rows are
# transcribed from the page as the Internet Archive captured it:
#
#   https://web.archive.org/web/20260715130050id_/
#     https://www.iec.ch/technical-committees-and-subcommittees
#
# cut to whole rows that cover every shape the page holds: a technical
# committee with its subcommittee, a technical area under TC 100 (the list
# states no working group below it), a project committee, a systems committee,
# CISPR and one of its subcommittees, the two joint technical committees with
# ISO and their subcommittees, and the rows of a technical committee, a
# subcommittee and a project committee with a successor, a dated decision, no
# date, no decision and no remark, in the order the page states them.
#
# The previous snapshot is the same cut from the capture of 2025-11-01
# (timestamp 20251101125530), where TA 15 is still stated by the table of
# current committees with its internal identifier, PC 128 is still current, and
# IEC/ISO JTC 3/JSC 3A is not yet stated.
# The names are the spec's own: a top-level constant is a constant of Object
# for the whole process, so a name the spec of another parser states would be
# reassigned by whichever file loads last.
IEC_CURRENT = "fixtures/iec-committees.json".freeze
IEC_PREVIOUS = "fixtures/iec-committees-previous.json".freeze
IEC_AT = "2026-07-15".freeze
IEC_EARLIER = "2025-11-01".freeze

describe Relaton::Org::Parsers::Iec do
  let(:content) { feed(IEC_CURRENT) }
  let(:units) { described_class.parse(content, at: IEC_AT) }
  let(:tc) { unit_of(units, "TC 3") }

  it "states one record per row of the list, and takes none from the rows a " \
     "table does not state" do
    expect(units.length).to eq(26)
    expect(units.map(&:id).uniq.length).to eq(26)
  end

  it "gives each unit the register URI of the internal identifier the list " \
     "gives it, and else of its reference" do
    expect(units.map(&:id)).to eq(
      %w[1222 1319 1297 23203 11827 1298 1327 3387 3403 49854 56344 1286
         1311 1310 1227 1232 1224 tc-52 tc-92 tc-98 sc-15c sc-31a sc-14b
         pc-118 ta-15 syc-comm].map do |id|
        "https://relaton.org/units/iec/#{id}"
      end,
    )
  end

  it "reads the kind of each unit from the grammar of its reference" do
    expect(units.map do |unit|
      [unit.identifiers.first.notation, unit.kind.concept, unit.kind.shared,
       unit.kind.duration]
    end).to eq(
      [
        ["TC 3", "Technical committee", "technical-committee", "standing"],
        ["SC 3C", "Subcommittee", "subcommittee", "standing"],
        ["TC 100", "Technical committee", "technical-committee", "standing"],
        ["PC 126", "Project committee", "project-committee", "time-bound"],
        ["SyC AAL", "Systems committee", "systems-committee", "standing"],
        ["CISPR", "CISPR and CIS/A … CIS/I", "technical-committee", "standing"],
        ["CIS/A", "CISPR and CIS/A … CIS/I", "technical-committee", "standing"],
        ["ISO/IEC JTC 1", "Joint technical committee",
         "joint-technical-committee", "standing"],
        ["ISO/IEC JTC 1/SC 29", "Subcommittee", "subcommittee", "standing"],
        ["IEC/ISO JTC 3", "Joint technical committee",
         "joint-technical-committee", "standing"],
        ["IEC/ISO JTC 3/JSC 3A", "JTC subcommittee", "joint-subcommittee",
         "standing"],
        ["TC 91", "Technical committee", "technical-committee", "standing"],
        ["TC 108", "Technical committee", "technical-committee", "standing"],
        ["TC 112", "Technical committee", "technical-committee", "standing"],
        ["TC 15", "Technical committee", "technical-committee", "standing"],
        ["TC 31", "Technical committee", "technical-committee", "standing"],
        ["TC 14", "Technical committee", "technical-committee", "standing"],
        ["TC 52", "Technical committee", "technical-committee", "standing"],
        ["TC 92", "Technical committee", "technical-committee", "standing"],
        ["TC 98", "Technical committee", "technical-committee", "standing"],
        ["SC 15C", "Subcommittee", "subcommittee", "standing"],
        ["SC 31A", "Subcommittee", "subcommittee", "standing"],
        ["SC 14B", "Subcommittee", "subcommittee", "standing"],
        ["PC 118", "Project committee", "project-committee", "time-bound"],
        ["TA 15", "Technical Area", "technical-area", "standing"],
        ["SyC COMM", "Systems committee", "systems-committee", "standing"],
      ],
    )
  end

  it "resolves every word of the reference grammar through the kinds scheme" do
    Relaton::Org::Parsers::Iec::Record::TERMS.each_value do |term|
      expect(Relaton::Org::Schemes.known?(:kinds, "iec", term)).to be(true)
    end
  end

  it "reads the kind of a standardization evaluation group from its " \
     "reference, a form the page read states no row of" do
    row = { "reference" => "SEG 15", "parent" => nil, "title" => nil,
            "id" => nil, "status" => nil, "remark" => nil }
    unit = described_class.parse(JSON.generate([row]), at: IEC_AT).first
    expect([unit.kind.concept, unit.kind.shared, unit.kind.duration])
      .to eq(["Standardization Evaluation Group", "evaluation-group",
              "time-bound"])
    expect(unit.names).to be_empty
    expect(unit.diagnostics).to be_empty
  end

  it "keeps the reference whole as the canonical identifier, with the " \
     "internal identifier beside it" do
    expect(tc.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq(
      [["iec-reference", "TC 3", true], ["iec-org-id", "1222", nil]],
    )
  end

  it "names a unit in English as the list does, and states no name the list " \
     "does not" do
    expect(tc.names.map { |name| [name.language, name.text] })
      .to eq([["en", "Documentation, graphical symbols and representations " \
                     "of technical information"]])
    expect(units.map { |unit| unit.names.length }).to all(be(1))
  end

  it "states the committee a subcommittee is under by its register URI" do
    sc = unit_of(units, "SC 3C")
    expect(sc.parents.map { |parent| parent.unit.ref })
      .to eq(["https://relaton.org/units/iec/1222"])
    expect(sc.parents.map(&:organization)).to all(be_nil)
  end

  it "states a technical area under its technical committee, and states no " \
     "working group because the list states none" do
    ta = unit_of(units, "TA 15")
    expect(ta.parents.map { |parent| parent.unit.ref })
      .to eq(["https://relaton.org/units/iec/1297"])
    expect(units.map { |unit| unit.kind.shared })
      .not_to include("working-group")
    expect(Relaton::Org::Schemes.identifier_schemes("iec")
      .first["notations"]).to include("TC 100/TA 15/WG 2")
  end

  it "states a joint technical committee as one record with two " \
     "organizations as its parents, in the order its reference names them" do
    expect(unit_of(units, "ISO/IEC JTC 1").parents.map do |parent|
      [parent.organization.abbreviation, parent.organization.ref]
    end).to eq([["ISO", "https://relaton.org/orgs/iso"],
                ["IEC", "https://relaton.org/orgs/iec"]])
    expect(unit_of(units, "IEC/ISO JTC 3").parents.map do |parent|
      [parent.organization.abbreviation, parent.organization.ref]
    end).to eq([["IEC", "https://relaton.org/orgs/iec"],
                ["ISO", "https://relaton.org/orgs/iso"]])
  end

  it "states a subcommittee of a joint technical committee under the " \
     "committee, and the joint subcommittee under its own" do
    expect(unit_of(units, "ISO/IEC JTC 1/SC 29").parents.map do |parent|
      parent.unit.ref
    end).to eq(["https://relaton.org/units/iec/3387"])
    expect(unit_of(units, "IEC/ISO JTC 3/JSC 3A").parents.map do |parent|
      parent.unit.ref
    end).to eq(["https://relaton.org/units/iec/49854"])
  end

  it "gives a joint committee and its subcommittees the reference ISO holds " \
     "them by, as an identifier the index resolves both records by" do
    expect(unit_of(units, "ISO/IEC JTC 1").identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq(
      [["iec-reference", "ISO/IEC JTC 1", true],
       ["iso-reference", "ISO/IEC JTC 1", nil],
       ["iec-org-id", "3387", nil]],
    )
    expect(units.select { |unit| unit.identifiers.length == 3 }
      .map { |unit| unit.identifiers.first.notation })
      .to eq(["ISO/IEC JTC 1", "ISO/IEC JTC 1/SC 29", "IEC/ISO JTC 3",
              "IEC/ISO JTC 3/JSC 3A"])
  end

  it "states IEC as an organization over a root, and CISPR over its " \
     "subcommittees" do
    ["TC 3", "PC 126", "SyC AAL", "CISPR"].each do |reference|
      expect(unit_of(units, reference).parents.map do |parent|
        parent.organization.ref
      end).to eq(["https://relaton.org/orgs/iec"])
    end
    expect(unit_of(units, "CIS/A").parents.map { |parent| parent.unit.ref })
      .to eq(["https://relaton.org/units/iec/1298"])
  end

  it "states the status the list states, with where it was read" do
    assignment = tc.status.first
    expect(assignment.status).to eq("active")
    expect(assignment.certainty).to eq("stated")
    expect(assignment.valid).to be_nil
    expect([assignment.source.feed, assignment.source.at]).to eq(
      ["iec-committee-list", IEC_AT],
    )
  end

  it "maps the words of the disbanded table through the status scheme" do
    expect(units.map do |unit|
      [unit.identifiers.first.notation, statuses_of(unit)]
    end).to eq(
      [
        ["TC 3", ["active"]], ["SC 3C", ["active"]], ["TC 100", ["active"]],
        ["PC 126", ["active"]], ["SyC AAL", ["active"]],
        ["CISPR", ["active"]], ["CIS/A", ["active"]],
        ["ISO/IEC JTC 1", ["active"]], ["ISO/IEC JTC 1/SC 29", ["active"]],
        ["IEC/ISO JTC 3", ["active"]], ["IEC/ISO JTC 3/JSC 3A", ["active"]],
        ["TC 91", ["active"]], ["TC 108", ["active"]], ["TC 112", ["active"]],
        ["TC 15", ["active"]], ["TC 31", ["active"]], ["TC 14", ["active"]],
        ["TC 52", ["concluded"]], ["TC 92", ["replaced"]],
        ["TC 98", ["replaced"]], ["SC 15C", ["replaced"]],
        ["SC 31A", ["concluded"]], ["SC 14B", ["concluded"]],
        ["PC 118", ["concluded"]], ["TA 15", ["concluded"]],
        ["SyC COMM", ["concluded"]]
      ],
    )
  end

  it "keeps an obsolete unit the remark names no successor for as concluded, " \
     "not as replaced" do
    expect(statuses_of(unit_of(units, "SC 14B"))).to eq(["concluded"])
  end

  it "states the merger of TC 52 into TC 91 with the deciding body and the " \
     "decision the remark names, and dates it as the remark dates it" do
    event = unit_of(units, "TC 52").events.first
    expect([event.type, event.date, event.certainty])
      .to eq(["merger", "1999-06-14", "stated"])
    expect(event.decided_by.to_yaml).to eq(
      "---\nname: Committee of Action\nabbreviation: CA\n",
    )
    expect(event.decision.identifier).to eq(
      "Decision N° 105 taken at the CA of 1999-06-14/15 in Geneva and " \
      "Decision N° 106/10 taken at the CA of 1999-10-21 in Kyoto",
    )
    expect(event.successors.map do |successor|
      [successor.ref, successor.notation]
    end).to eq([["https://relaton.org/units/iec/1286", "TC 91"]])
  end

  it "dates the event of a transformation where the remark states the " \
     "decision and its date" do
    event = unit_of(units, "TC 98").events.first
    expect([event.type, event.date, event.certainty])
      .to eq(["replacement", "2005-05", "stated"])
    expect(event.decided_by.abbreviation).to eq("SMB")
    expect(event.decision.identifier).to eq("see SMB/3019/QP and SMB/3019A/RV")
    expect(event.successors.map(&:notation)).to eq(["TC 112"])
  end

  it "dates the event of a subcommittee at the meeting the remark states, " \
     "with no deciding body and no decision it does not name" do
    event = unit_of(units, "SC 31A").events.first
    expect([event.type, event.date, event.certainty])
      .to eq(["conclusion", "2004-10-06", "stated"])
    expect(event.decided_by).to be_nil
    expect(event.decision).to be_nil
    expect(event.successors).to be_empty
  end

  it "dates the event a decision numbered with its month" do
    event = unit_of(units, "PC 118").events.first
    expect([event.type, event.date]).to eq(["conclusion", "2018-03"])
    expect(event.decided_by.abbreviation).to eq("SMB")
    expect(event.decision.identifier).to eq("DECISION 2018/03")
  end

  it "states no date for a decision the remark numbers without one" do
    event = unit_of(units, "SC 15C").events.first
    expect([event.type, event.date]).to eq(["replacement", nil])
    expect(event.decided_by.abbreviation).to eq("SMB")
    expect(event.decision.identifier).to eq("see SMB-Decision 123/12")
  end

  it "states no date the remark does not state, where the remark is a log of " \
     "the unit rather than a decision about it" do
    event = unit_of(units, "SyC COMM").events.first
    expect([event.type, event.date, event.decided_by, event.decision,
            event.successors]).to eq(["conclusion", nil, nil, nil, []])
  end

  it "states the successor a disbanded unit's work was taken over by" do
    event = unit_of(units, "TA 15").events.first
    expect(event.successors.map(&:notation)).to eq(["TC 100"])
    expect(unit_of(units, "TC 92").events.first.successors.map(&:notation))
      .to eq(["TC 108"])
  end

  it "holds the status for the interval the remark states, and no interval " \
     "where it states none" do
    expect(unit_of(units, "TC 52").status.first.valid.from).to eq("1999-06-14")
    expect(unit_of(units, "TC 92").status.first.valid).to be_nil
  end

  it "reads the facts of every record from the list, named with its digest" do
    digest = Digest::SHA256.hexdigest(content)
    expect(units.map { |unit| unit.sources.map(&:sha256) })
      .to all(eq([digest]))
    expect(units.map { |unit| unit.sources.map(&:at) }).to all(eq([IEC_AT]))
    expect(units.first.sources.first.page)
      .to eq("https://www.iec.ch/technical-committees-and-subcommittees")
  end

  it "reports nothing on any record, because the schemes hold all the list " \
     "states, the duration of a technical area among it" do
    expect(units.flat_map(&:diagnostics)).to be_empty
    expect(unit_of(units, "TA 15").kind.to_yaml).to eq(
      "---\nscheme: iec\nconcept: Technical Area\nshared: technical-area\n" \
      "duration: standing\n",
    )
  end

  it "carries a status no scheme knows and reports it, instead of dropping " \
     "it" do
    rows = JSON.parse(content)
    row = rows.find { |entry| entry["reference"] == "TC 92" }
    row["status"] = "Dissolved"
    unit = described_class.parse(JSON.generate(rows), at: IEC_AT)
      .find { |found| found.identifiers.any? { |i| i.notation == "TC 92" } }
    expect(unit.status.first.status).to eq("Dissolved")
    expect(unit.diagnostics.map(&:to_s)).to eq(
      ["#{unit.id} status[0]: \"Dissolved\" is not a shared value of " \
       "status v2"],
    )
  end

  it "carries a reference form no scheme knows and reports it, instead of " \
     "guessing a kind" do
    row = { "reference" => "XYZ 1", "parent" => nil, "title" => nil,
            "id" => nil, "status" => nil, "remark" => nil }
    unit = described_class.parse(JSON.generate([row]), at: IEC_AT).first
    expect(unit.kind.concept).to eq("XYZ")
    expect(unit.diagnostics.map(&:to_s)).to eq(
      [
        "#{unit.id} kind.concept: kinds v4 " \
        "(relaton/org/schemes/kinds.yaml): iec has no shared value for " \
        "\"XYZ\" at #{unit.id}",
        "#{unit.id} kind.shared: \"XYZ\" is not a shared value of kinds v4",
        "#{unit.id} kind.duration: nil is not a shared value of kinds v4",
      ],
    )
  end

  it "reads the kind of a joint project committee, which the list states " \
     "among its disbanded rows" do
    row = { "reference" => "ISO/IEC JPC 2", "parent" => nil,
            "title" => "Energy efficiency and renewable energy sources - " \
                       "Common international terminology",
            "id" => nil, "status" => "Disbanded", "remark" => "" }
    unit = described_class.parse(JSON.generate([row]), at: IEC_AT).first
    expect([unit.kind.concept, unit.kind.shared, unit.kind.duration])
      .to eq(["Joint Project Committee (JPC)", "joint-project-committee",
              "time-bound"])
    expect(unit.diagnostics).to be_empty
  end

  it "carries the kind word of a reference no scheme holds, and never the " \
     "name of a body the reference begins with" do
    rows = [
      { "reference" => "ISO/IEC XYZ 2", "parent" => nil, "title" => nil,
        "id" => nil, "status" => nil, "remark" => nil },
      { "reference" => "IEC XYZ 1", "parent" => nil, "title" => nil,
        "id" => nil, "status" => nil, "remark" => nil },
    ]
    units = described_class.parse(JSON.generate(rows), at: IEC_AT)
    expect(units.map { |unit| [unit.kind.concept, unit.kind.shared] })
      .to eq([["XYZ", "XYZ"], ["XYZ", "XYZ"]])
    expect(units.map do |unit|
      unit.parents.map { |parent| parent.organization.ref }
    end).to eq([%w[https://relaton.org/orgs/iso https://relaton.org/orgs/iec],
                ["https://relaton.org/orgs/iec"]])
  end

  it "leaves the concept of a reference that names bodies alone unset, and " \
     "reports it" do
    row = { "reference" => "ISO/IEC", "parent" => nil, "title" => nil,
            "id" => nil, "status" => nil, "remark" => nil }
    unit = described_class.parse(JSON.generate([row]), at: IEC_AT).first
    expect([unit.kind.concept, unit.kind.shared, unit.kind.duration])
      .to eq([nil, nil, nil])
    expect(unit.diagnostics.map(&:to_s)).to eq(
      [
        "#{unit.id} kind.concept: kinds v4 " \
        "(relaton/org/schemes/kinds.yaml): iec has no shared value for \"\" " \
        "at #{unit.id}",
        "#{unit.id} kind.shared: nil is not a shared value of kinds v4",
        "#{unit.id} kind.duration: nil is not a shared value of kinds v4",
      ],
    )
  end

  describe "a snapshot read against the previous one" do
    let(:previous) do
      described_class.parse(feed(IEC_PREVIOUS), at: IEC_EARLIER)
    end
    let(:snapshot) do
      described_class.parse(content, at: IEC_AT, previous: previous)
    end

    it "states one record for each unit of the two snapshots" do
      expect(snapshot.length).to eq(27)
      expect(snapshot.map(&:id).uniq.length).to eq(27)
    end

    it "concludes a unit the snapshot no longer states, with the certainty " \
       "of the inference" do
      concluded = unit_of(snapshot, "PC 128")
      event = concluded.events.last
      expect([event.type, event.date, event.certainty])
        .to eq(["conclusion", IEC_AT, "inferred"])
      expect(event.decision.identifier).to eq(
        "previous sha256:#{Digest::SHA256.hexdigest(feed(IEC_PREVIOUS))}; " \
        "current sha256:#{Digest::SHA256.hexdigest(content)}",
      )
      expect(statuses_of(concluded)).to eq(%w[active concluded])
      expect(concluded.status.last.valid.from).to eq(IEC_AT)
      expect(concluded.status.last.certainty).to eq("inferred")
      expect(concluded.sources.map(&:at)).to eq([IEC_EARLIER, IEC_AT])
    end

    it "keeps the register URI and the internal identifier of a unit the " \
       "list moves from the current table to the disbanded one" do
      ta = unit_of(snapshot, "TA 15")
      expect(ta.id).to eq("https://relaton.org/units/iec/10039")
      expect(ta.identifiers.map do |identifier|
        [identifier.scheme, identifier.notation]
      end).to eq([["iec-reference", "TA 15"], ["iec-org-id", "10039"]])
      expect(statuses_of(ta)).to eq(%w[active concluded])
      expect(ta.events.map { |event| [event.type, event.date] })
        .to eq([["conclusion", nil]])
      expect(ta.sources.map(&:at)).to eq([IEC_AT])
    end

    it "adds nothing to a unit both snapshots state as disbanded" do
      carried = unit_of(snapshot, "TC 52")
      expect(carried.events.map(&:type)).to eq(["merger"])
      expect(statuses_of(carried)).to eq(["concluded"])
    end

    it "adds nothing to an active unit" do
      carried = unit_of(snapshot, "TC 3")
      expect(carried.events).to be_empty
      expect(statuses_of(carried)).to eq(["active"])
    end

    it "concludes a unit once, across the snapshots that keep missing it" do
      at = "2026-09-01"
      again = described_class.parse(content, at: at, previous: snapshot)
      concluded = unit_of(again, "PC 128")
      expect(concluded.events.map(&:type)).to eq(%w[conclusion])
      expect(statuses_of(concluded)).to eq(%w[active concluded])
      expect(concluded.sources.map(&:at)).to eq([IEC_EARLIER, IEC_AT])
    end

    it "reports nothing on any record of the two snapshots" do
      expect(snapshot.flat_map(&:diagnostics)).to be_empty
    end
  end

  describe "the register it writes" do
    it "writes one YAML file per unit, named by the part of its URI that is " \
       "its own, that reads back as the record" do
      Dir.mktmpdir do |dir|
        paths = described_class.write(units, dir)
        expect(paths.map { |path| File.basename(path) }).to eq(
          %w[1222.yaml 1319.yaml 1297.yaml 23203.yaml 11827.yaml 1298.yaml
             1327.yaml 3387.yaml 3403.yaml 49854.yaml 56344.yaml 1286.yaml
             1311.yaml 1310.yaml 1227.yaml 1232.yaml 1224.yaml tc-52.yaml
             tc-92.yaml tc-98.yaml sc-15c.yaml sc-31a.yaml sc-14b.yaml
             pc-118.yaml ta-15.yaml syc-comm.yaml],
        )
        read = Relaton::Org::Unit.from_yaml(File.read(paths.first))
        expect(read.to_yaml).to eq(unit_of(units, "TC 3").to_yaml)
      end
    end
  end
end
