require "digest"
require "tmpdir"

# The pages ITU published on 2026-12-05 (relaton/org-units-research itu.md
# section 1), cut to what the parser reads: the study groups page of the two
# study periods the lists application still serves, the structure and the
# management list of study group 15 for each of them, the mandate page of that
# study group, the two pages that state a merger, the focus groups in operation
# and three that completed their activities, and for ITU-R the study groups
# page,
# the page of one study group and the Disbanded Groups page.
ITU_AT = "2026-12-05".freeze
ITU_EARLIER = "2026-11-05".freeze

ITU_LISTS = "https://www.itu.int/net4/ITU-T/lists".freeze
ITU_T = "https://www.itu.int/en/ITU-T".freeze
ITU_R = "https://www.itu.int/en/ITU-R".freeze

describe Relaton::Org::Parsers::Itu do
  let(:parser) { described_class }

  let(:indexes) do
    [
      page("#{ITU_T}/studygroups/2022-2024/Pages/default.aspx",
           "itu-t-studygroups-2022-2024.html"),
      page("#{ITU_T}/studygroups/Pages/default.aspx",
           "itu-t-studygroups-2025-2028.html"),
    ]
  end
  let(:structures) do
    [
      page("#{ITU_LISTS}/sgstructure.aspx?Group=15&Period=17",
           "itu-t-sgstructure-15-2022-2024.html"),
      page("#{ITU_LISTS}/sgstructure.aspx?Group=15&Period=18",
           "itu-t-sgstructure-15-2025-2028.html"),
    ]
  end
  let(:pages) do
    {
      index: indexes,
      structures: structures,
      managements: [
        page("#{ITU_LISTS}/mgmt.aspx?Group=15&Period=18",
             "itu-t-management-15-2025-2028.html"),
      ],
      mandates: [
        page("#{ITU_T}/studygroups/2025-2028/15/Pages/mandate.aspx",
             "itu-t-mandate-15-2025-2028.html"),
      ],
      histories: [
        page("#{ITU_T}/studygroups/2022-2024/09/Pages/default.aspx",
             "itu-t-sg9-2022-2024.html"),
        page("#{ITU_T}/studygroups/2025-2028/17/Pages/history.aspx",
             "itu-t-sg17-history.html"),
      ],
      focus_groups: [
        page("#{ITU_T}/focusgroups/Pages/default.aspx",
             "itu-t-focus-groups.html"),
      ],
      concluded: [
        page("#{ITU_T}/focusgroups/Pages/concluded.aspx",
             "itu-t-focus-groups-concluded.html"),
      ],
    }
  end
  let(:units) { parser.parse(pages, at: ITU_AT, sector: "itu-t") }
  let(:radios) do
    {
      index: [page("#{ITU_R}/study-groups/Pages/default.aspx",
                   "itu-r-study-groups.html")],
      structures: [page("#{ITU_R}/study-groups/rsg5",
                        "itu-r-study-group-5.html")],
      disbanded: [page("#{ITU_R}/study-groups/Pages/Disbanded-Groups.aspx",
                       "itu-r-disbanded-groups.html")],
    }
  end
  let(:radio_units) { parser.parse(radios, at: ITU_AT, sector: "itu-r") }

  # One page as a run fetched it, from the fixture that holds what it stated
  def page(url, file)
    parser::Page.new(url: url,
                     content: read_fixture(file))
  end

  # The record of a unit, by the last segment of its register URI
  def unit_of(records, slug)
    records.find { |unit| unit.id.end_with?("/#{slug}") }
  end

  # What a record states of a status, its period and the date it holds from
  def statuses_of(unit)
    unit.status.map { |assignment| [assignment.status, assignment.period] }
  end

  it "states one record per unit the pages state, in one register" do
    expect(units.length).to eq(32)
    expect(units.map(&:id).uniq.length).to eq(32)
    expect(units.map(&:id)).to all(start_with("https://relaton.org/units/itu-t/"))
  end

  it "mints a study group's register URI from the number ITU states it by, " \
     "so that it keeps one URI across the periods that spell it " \
     "differently" do
    expect(units.map do |unit|
      [unit.id.split("/").last, unit.identifiers.map(&:notation)]
    end)
      .to include(
        ["sg15", %w[SG15]],
        ["sg9", %w[SG9 Study\ Group\ 9]],
        ["wp1-15", %w[WP1/15]],
        ["q2-15", %w[Q2/15]],
        ["tsag", %w[TSAG]],
      )
  end

  it "reads the kind of each unit through the kinds scheme, with the " \
     "duration the shared concept carries" do
    expect(units.map do |unit|
      [unit.id.split("/").last, unit.kind.concept, unit.kind.shared,
       unit.kind.duration]
    end).to include(
      ["sg21", "Study Group", "study-group", "period-bound"],
      ["wp1-15", "WP", "working-party", "period-bound"],
      ["q2-15", "Q", "question", "time-bound"],
      ["tsag", "Telecommunication Standardization Advisory Group",
       "advisory-group", "standing"],
      ["scv", "Standardization Committee for Vocabulary", "technical-committee",
       "standing"],
      ["fg-aienergy", "FG", "focus-group", "time-bound"],
    )
  end

  it "carries each acronym whole as the page spells it, with the scheme the " \
     "register holds for its kind" do
    expect(unit_of(units, "wp1-15").identifiers.map do |identifier|
      [identifier.scheme, identifier.notation]
    end).to eq([["itu-t-wp", "WP1/15"]])
    expect(unit_of(units, "q2-15").identifiers.map(&:scheme)).to eq(["itu-t-q"])
    expect(unit_of(units, "fg-aienergy").identifiers.map(&:scheme))
      .to eq(["itu-fg"])
    expect(unit_of(units, "tsag").identifiers.map(&:scheme)).to eq([nil])
  end

  it "dates every assignment of a study period by the years of the period " \
     "and names the period in the body's own words" do
    assignment = unit_of(units, "wp1-15").status.find do |stated|
      stated.period == "2022-2024"
    end
    expect([assignment.status, assignment.period, assignment.certainty])
      .to eq(%w[active 2022-2024 stated])
    expect([assignment.valid.from, assignment.valid.to]).to eq(%w[2022 2024])
    expect([assignment.source.feed, assignment.source.at])
      .to eq(["itu-list-sgstructure", ITU_AT])
  end

  it "states one assignment per period a structure states a unit in, in the " \
     "order they happened" do
    expect(statuses_of(unit_of(units, "wp1-15")))
      .to eq([%w[active 2022-2024], %w[active 2025-2028]])
    expect(unit_of(units, "wp1-15").names.map do |name|
      [name.valid.from, name.text]
    end).to eq(
      [["2022", "Transport aspects of access, home and smart grid networks"],
       ["2025", "Optical networks for access and home"]],
    )
  end

  it "states a working party's parent as its study group, and a question's " \
     "as the working party the structure lists it under" do
    expect(unit_of(units, "wp1-15").parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-t/sg15"])
    expect(unit_of(units, "q2-15").parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-t/wp1-15"])
  end

  it "states a study group's parent as its sector, held as an organization" do
    parent = unit_of(units, "sg21").parents.first
    expect(parent.unit).to be_nil
    expect([parent.organization.ref, parent.organization.abbreviation])
      .to eq(["https://relaton.org/orgs/itu-t", "ITU-T"])
  end

  it "states the merger of the study groups WTSA-24 consolidated, decided by " \
     "the assembly and with both predecessors, and dates it not because the " \
     "page dates it not" do
    event = unit_of(units, "sg21").events.first
    expect(event.type).to eq("merger")
    expect(event.date).to be_nil
    expect(event.decided_by.abbreviation).to eq("WTSA-24")
    expect(event.predecessors.map(&:ref)).to eq(
      ["https://relaton.org/units/itu-t/sg16", "https://relaton.org/units/itu-t/sg9"],
    )
    expect(event.predecessors.map(&:notation)).to eq(%w[SG16 SG9])
    expect(event.certainty).to eq("stated")
  end

  it "keeps a predecessor of a merger as a record of its own, terminated by " \
     "the list and replaced by the merger, with the event that names its " \
     "successor" do
    merged = unit_of(units, "sg9")
    expect(statuses_of(merged))
      .to eq([%w[active 2022-2024], %w[concluded 2025-2028], ["replaced", nil]])
    expect(merged.status.last.certainty).to eq("stated")
    expect(merged.events.map(&:type)).to eq(["merger"])
    expect(merged.events.first.successors.map(&:ref))
      .to eq(["https://relaton.org/units/itu-t/sg21"])
  end

  it "dates the merger TSAG agreed to by the year its history page states" do
    event = unit_of(units, "sg17").events.first
    expect([event.type, event.date, event.decided_by.abbreviation])
      .to eq(["merger", "2001", "TSAG"])
    expect(event.predecessors.map(&:ref)).to eq(
      ["https://relaton.org/units/itu-t/sg7", "https://relaton.org/units/itu-t/sg10"],
    )
  end

  it "states the change of state of a study group the terminated lists name, " \
     "which the pages date not" do
    terminated = unit_of(units, "sg4")
    expect(statuses_of(terminated))
      .to eq([%w[concluded 2022-2024], %w[concluded 2025-2028]])
    expect(terminated.status.map(&:valid)).to all(be_nil)
    expect(terminated.events.map { |event| [event.type, event.date] })
      .to eq([["state-change", nil]])
  end

  it "holds the posts the management list states, with the shared role of " \
     "the title it prints and the period it states them for" do
    chair = unit_of(units, "sg15").posts.first
    expect([chair.role, chair.holder.name, chair.period])
      .to eq(["chair", "Glenn PARSONS", "2025-2028"])
    expect([chair.term.from, chair.term.to]).to eq(%w[2025 2028])
    expect(unit_of(units, "sg15").posts.map(&:role))
      .to eq(%w[chair vice-chair vice-chair])
  end

  it "sets a post aside whose title no vocabulary holds, and says so" do
    snapshot = parser::Snapshot.new(pages, at: ITU_AT, sector: "itu-t")
    expect(snapshot.set_aside)
      .to eq(["Regional groups", "SG15RG-AFR", "sg15 Advisor"])
    expect(unit_of(units, "sg15").posts.length).to eq(3)
  end

  it "holds the scope the mandate page states, for the period it names" do
    scope = unit_of(units, "sg15").scope.first
    expect(scope.text).to start_with("ITU T Study Group 15 is responsible in")
    expect([scope.period, scope.language]).to eq(["2025-2028", "en"])
    expect([scope.valid.from, scope.valid.to]).to eq(%w[2025 2028])
  end

  it "states the months a focus group page states, at the precision it " \
     "states them" do
    in_operation = unit_of(units, "fg-aienergy")
    expect(in_operation.status.map { |a| [a.status, a.period, a.valid.from] })
      .to eq([["active", nil, "2026-10"]])
    expect(in_operation.events.map { |e| [e.type, e.date] })
      .to eq([["formation", "2026-10"]])
    expect(in_operation.parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-t/sg5"])

    completed = unit_of(units, "fg-tbfxg")
    expect(completed.status.map { |a| [a.status, a.valid.from] })
      .to eq([["concluded", "2024-04"]])
    expect(completed.events.map { |e| [e.type, e.date] })
      .to eq([["formation", "2021-12"], ["state-change", "2024-04"]])
  end

  it "states a group related to the sector as active with the certainty of " \
     "an inference, because the page states no status of it" do
    tsag = unit_of(units, "tsag")
    expect(statuses_of(tsag)).to eq([%w[active 2022-2024],
                                     %w[active 2025-2028]])
    expect(tsag.status.map(&:certainty)).to all(eq("inferred"))
    expect(tsag.status.last.valid.from).to eq("2025")
  end

  it "reads the facts of every record from the page that states them, named " \
     "with its address, the time of the fetch and the digest of what it held" do
    source = unit_of(units, "wp1-15").sources.first
    expect(source.page).to start_with("#{ITU_LISTS}/sgstructure.aspx?Group=15")
    expect(source.at).to eq(ITU_AT)
    expect(source.sha256).to eq(
      Digest::SHA256.hexdigest(
        read_fixture("itu-t-sgstructure-15-2022-2024.html"),
      ),
    )
  end

  it "reports nothing on any record of ITU-T, because the vocabularies hold " \
     "all it states" do
    expect(units.flat_map(&:diagnostics)).to be_empty
  end

  it "reports a kind no vocabulary holds, and carries it as the page states " \
     "it" do
    committee = unit_of(radio_units, "sc")
    expect(committee.kind.concept)
      .to eq("Special Committee on Regulatory/Procedural Matters")
    expect(committee.diagnostics.map(&:to_s)).to eq(
      [
        "#{committee.id} kind.concept: kinds v2 " \
        "(relaton/org/schemes/kinds.yaml): itu has no shared value for " \
        "\"Special Committee on Regulatory/Procedural Matters\" at " \
        "#{committee.id}",
        "#{committee.id} kind.shared: \"Special Committee on Regulatory/" \
        "Procedural Matters\" is not a shared value of kinds v2",
        "#{committee.id} kind.duration: nil is not a shared value of kinds v2",
      ],
    )
    expect(radio_units.flat_map(&:diagnostics).length).to eq(3)
  end

  it "reads the ITU-R register from the pages of the sector, and dates its " \
     "assignments by the study period its page states" do
    expect(radio_units.map(&:id)).to all(start_with("https://relaton.org/units/itu-r/"))
    expect(unit_of(radio_units, "sg5").status.map do |a|
      [a.status, a.period, a.valid.from, a.valid.to]
    end).to eq([["active", "2023-2027", "2023", "2027"]])
    parents = unit_of(radio_units, "wp-5d").parents
    expect(parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-r/sg5"])
    expect(unit_of(radio_units, "wp-5d").identifiers.map do |identifier|
      [identifier.scheme, identifier.notation]
    end).to eq([["itu-r-wp", "WP 5D"]])
  end

  it "states a joint task group as one record with every study group its " \
     "notation names as a parent" do
    joint = unit_of(radio_units, "jtg-1-6-8-9")
    expect(joint.parents.map { |parent| parent.unit&.ref }).to eq(
      %w[sg1 sg6 sg8 sg9].map do |slug|
        "https://relaton.org/units/itu-r/#{slug}"
      end,
    )
    expect([joint.kind.concept, joint.kind.shared]).to eq(["Joint Task Group",
                                                           "task-group"])
    expect(joint.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation]
    end).to eq([["itu-r-jtg", "JTG 1-6-8-9"]])
  end

  it "states a task group's parent as the study group its module is named " \
     "after, and a disbanded study group's as the sector" do
    task = unit_of(radio_units, "tg-1-5").parents
    expect(task.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-r/sg1"])
    group = unit_of(radio_units, "sg8").parents
    expect(group.map { |parent| parent.organization&.ref })
      .to eq(["https://relaton.org/orgs/itu-r"])
  end

  it "concludes every group the Disbanded Groups page names, which it dates " \
     "not, with no period and no validity" do
    %w[tg-1-5 tg-1-6 tg-1-7 tg-1-8 tg-1-9 tg-6-1 tg-6-9 jtg-1-6-8-9 wp-6b wp-6e
       wp-6j wp-6m wp-6p wp-6q wp-6s sc sg2 sg8].each do |slug|
      expect(unit_of(radio_units, slug).status.map do |assignment|
        [assignment.status, assignment.period, assignment.valid,
         assignment.certainty]
      end).to eq([["concluded", nil, nil, "stated"]])
    end
  end

  describe "a snapshot read against the previous one" do
    let(:previous) do
      parser.parse(
        { index: [indexes.first], structures: [structures.first] },
        at: ITU_EARLIER, sector: "itu-t",
      )
    end
    let(:snapshot) do
      parser.parse(
        { index: [indexes.last], structures: [structures.last],
          histories: pages[:histories] },
        at: ITU_AT, sector: "itu-t", previous: previous,
      )
    end

    it "concludes a unit the snapshot no longer states, with the certainty " \
       "of the inference and the date of the snapshot" do
      concluded = unit_of(snapshot, "q1-15")
      event = concluded.events.last
      expect(event.type).to eq("conclusion")
      expect([event.date, event.certainty]).to eq([ITU_AT, "inferred"])
      expect(concluded.status.last.certainty).to eq("inferred")
      expect(concluded.status.last.valid.from).to eq(ITU_AT)
      expect(concluded.sources.map(&:at)).to eq([ITU_EARLIER])
      expect(concluded.status.last.source.feed).to eq("itu-t-pages")
      expect(concluded.status.last.source.sha256).to eq(
        Digest::SHA256.hexdigest(
          ([indexes.last,
            structures.last] + pages[:histories]).map(&:content).join,
        ),
      )
    end

    it "keeps the assignments of the periods the snapshot did not read again " \
       "and adds the ones it states" do
      expect(statuses_of(unit_of(snapshot, "sg15")))
        .to eq([%w[active 2022-2024], %w[active 2025-2028]])
      expect(unit_of(snapshot, "sg15").sources.map(&:at)).to all(eq(ITU_AT))
    end

    it "states the event of a status the snapshot states differently" do
      merged = unit_of(snapshot, "sg9")
      expect(merged.events.map(&:type)).to eq(%w[merger state-change])
      expect(merged.events.last.date).to eq(ITU_AT)
      expect(statuses_of(merged).last).to eq(["replaced", nil])
    end

    it "concludes a unit once, across the snapshots that keep missing it" do
      again = parser.parse(
        { index: [indexes.last], structures: [structures.last] },
        at: "2026-12-06", sector: "itu-t", previous: snapshot,
      )
      concluded = unit_of(again, "q1-15")
      expect(concluded.events.map(&:type)).to eq(["conclusion"])
      expect(concluded.sources.map(&:at)).to eq([ITU_EARLIER])
    end

    it "reports nothing on any record of the two snapshots" do
      expect(snapshot.flat_map(&:diagnostics)).to be_empty
    end
  end

  describe "the register it writes" do
    it "writes one YAML file per unit, named by the last segment of its " \
       "register URI, that reads back as the record" do
      Dir.mktmpdir do |dir|
        paths = parser.write(units, dir)
        expect(paths.map { |path| File.basename(path) })
          .to include("sg21.yaml", "wp1-15.yaml", "q2-15.yaml", "tsag.yaml")
        read = Relaton::Org::Unit.from_yaml(File.read(paths.first))
        expect(read.to_yaml).to eq(units.first.to_yaml)
      end
    end
  end
end
