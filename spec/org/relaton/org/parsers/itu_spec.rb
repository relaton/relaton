require "digest"
require "tmpdir"

# The pages ITU published on 2026-12-05, cut to what the parser reads: the
# study groups page of the two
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
      page("#{ITU_LISTS}/sgstructure.aspx?Group=20&Period=18",
           "itu-t-sgstructure-20-2025-2028.html"),
      page("#{ITU_LISTS}/sgstructure.aspx?Group=21&Period=18",
           "itu-t-sgstructure-21-2025-2028.html"),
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
                        "itu-r-study-group-5.html"),
                   page("#{ITU_R}/study-groups/rsg6",
                        "itu-r-study-group-6.html")],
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

  # What a record states of a status and the period that states it
  def assignments_of(unit)
    unit.status.map { |assignment| [assignment.status, assignment.period] }
  end

  it "states one record per unit the pages state, in one register" do
    expect(units.length).to eq(46)
    expect(units.map(&:id).uniq.length).to eq(46)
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
      ["fg-aienergy", "Focus Group", "focus-group", "time-bound"],
    )
  end

  it "carries each acronym whole as the page spells it, with the scheme the " \
     "register holds for its kind" do
    expect(unit_of(units, "WP1/15").identifiers.map do |identifier|
      [identifier.scheme, identifier.notation]
    end).to eq([["itu-t-wp", "WP1/15"]])
    expect(unit_of(units, "Q2/15").identifiers.map(&:scheme)).to eq(["itu-t-q"])
    expect(unit_of(units, "FG-AIEnergy").identifiers.map(&:scheme))
      .to eq(["itu-fg"])
    expect(unit_of(units, "TSAG").identifiers.map(&:scheme)).to eq([nil])
  end

  it "dates every assignment of a study period by the years of the period " \
     "and names the period in the body's own words" do
    assignment = unit_of(units, "WP1/15").status.find do |stated|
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
    expect(assignments_of(unit_of(units, "WP1/15")))
      .to eq([%w[active 2022-2024], %w[active 2025-2028]])
    expect(unit_of(units, "WP1/15").names.map do |name|
      [name.valid.from, name.text]
    end).to eq(
      [["2022", "Transport aspects of access, home and smart grid networks"],
       ["2025", "Optical networks for access and home"]],
    )
  end

  it "states a working party's parent as its study group, and a question's " \
     "as the working party the structure lists it under" do
    expect(unit_of(units, "WP1/15").parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-t/sg15"])
    expect(unit_of(units, "Q2/15").parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-t/wp1-15"])
  end

  it "states a study group's parent as its sector, held as an organization" do
    parent = unit_of(units, "SG21").parents.first
    expect(parent.unit).to be_nil
    expect([parent.organization.ref, parent.organization.abbreviation])
      .to eq(["https://relaton.org/orgs/itu-t", "ITU-T"])
  end

  it "states a regional group a structure table names as a unit, keyed from " \
     "its designation, under the study group its acronym names" do
    group = unit_of(units, "SG15RG-AFR")
    expect(group.id).to eq("https://relaton.org/units/itu-t/sg15rg-afr")
    expect([group.kind.concept, group.kind.shared, group.kind.duration])
      .to eq(["RG", "regional-group", "standing"])
    expect(group.parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-t/sg15"])
    expect(group.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation]
    end).to eq([[nil, "SG15RG-AFR"]])
  end

  it "states an ad hoc group and a joint coordination activity a structure " \
     "table names as units, each under the units the page states" do
    ad_hoc = unit_of(units, "AHG-EEM")
    expect([ad_hoc.id.split("/").last, ad_hoc.kind.concept,
            ad_hoc.kind.shared]).to eq(["ahg-eem", "AHG", "ad-hoc-group"])
    expect(ad_hoc.parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-t/sg20"])

    joint = unit_of(units, "JCA-IoT, DT and SSC&C")
    expect([joint.kind.concept, joint.kind.shared])
      .to eq(["JCA", "coordination-group"])
    expect(joint.parents.map { |parent| parent.organization&.ref })
      .to eq(["https://relaton.org/orgs/itu-t"])
  end

  it "states every group a structure table names that is neither a working " \
     "party nor a question, in the kind the vocabularies give its word" do
    kinds = units.to_h do |unit|
      [unit.identifiers.first&.notation,
       [unit.kind.concept, unit.kind.shared]]
    end
    expect(kinds).to include(
      "SG15RG-AFR" => ["RG", "regional-group"],
      "SG20RG-AFR" => ["RG", "regional-group"],
      "AHG-EAI" => ["AHG", "ad-hoc-group"],
      "AHG-EEM" => ["AHG", "ad-hoc-group"],
      "JCA-IoT, DT and SSC&C" => ["JCA", "coordination-group"],
      "JCG-IoTSec" => ["JCG", "coordination-group"],
      "JCG-Trust" => ["JCG", "coordination-group"],
      "IRG-AVA" => ["IRG", "rapporteur-group"],
      "JVET" => ["JVET", "joint-committee"],
      "FG-EAI" => ["FG", "focus-group"],
    )
  end

  it "reads a focus group a structure table lists as the unit its own page " \
     "records, with the study group the table states as its parent" do
    group = unit_of(units, "FG-AI4SSC")
    expect(group.kind.shared).to eq("focus-group")
    expect(group.parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-t/sg20"])
    expect(assignments_of(group)).to eq([%w[active 2025-2028],
                                         ["active", nil]])
  end

  it "holds the kind of every word a structure table names a group by, " \
     "including the ones no other page of the sector records" do
    expect(%w[RG AHG JCA JCG IRG QSDG CASC CG JVET FG].map do |word|
      Relaton::Org::Schemes.resolve(:kinds, "itu", word)
    end).to eq(
      %w[regional-group ad-hoc-group coordination-group coordination-group
         rapporteur-group working-group steering-committee
         correspondence-group joint-committee focus-group],
    )
  end

  it "states the merger of the study groups WTSA-24 consolidated, decided by " \
     "the assembly and with both predecessors, and dates it not because the " \
     "page dates it not" do
    event = unit_of(units, "SG21").events.first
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
    merged = unit_of(units, "SG9")
    expect(assignments_of(merged))
      .to eq([%w[active 2022-2024], %w[concluded 2025-2028], ["replaced", nil]])
    expect(merged.status.last.certainty).to eq("stated")
    expect(merged.events.map(&:type)).to eq(["merger"])
    expect(merged.events.first.successors.map(&:ref))
      .to eq(["https://relaton.org/units/itu-t/sg21"])
  end

  it "dates the merger TSAG agreed to by the year its history page states" do
    event = unit_of(units, "SG17").events.first
    expect([event.type, event.date, event.decided_by.abbreviation])
      .to eq(["merger", "2001", "TSAG"])
    expect(event.predecessors.map(&:ref)).to eq(
      ["https://relaton.org/units/itu-t/sg7", "https://relaton.org/units/itu-t/sg10"],
    )
  end

  it "states the change of state of a study group the terminated lists name, " \
     "which the pages date not" do
    terminated = unit_of(units, "Study Group 4")
    expect(assignments_of(terminated))
      .to eq([%w[concluded 2022-2024], %w[concluded 2025-2028]])
    expect(terminated.status.map(&:valid)).to all(be_nil)
    expect(terminated.events.map { |event| [event.type, event.date] })
      .to eq([["state-change", nil]])
  end

  it "holds the posts the management list states, with the shared role of " \
     "the title it prints and the period it states them for" do
    chair = unit_of(units, "SG15").posts.first
    expect([chair.role, chair.holder.name, chair.period])
      .to eq(["chair", "Glenn PARSONS", "2025-2028"])
    expect([chair.term.from, chair.term.to]).to eq(%w[2025 2028])
    expect(unit_of(units, "SG15").posts.map(&:role))
      .to eq(%w[chair vice-chair vice-chair advisor])
  end

  it "sets aside the headings of a structure table, which name no unit, and " \
     "says so" do
    snapshot = parser::Snapshot.new(pages, at: ITU_AT, sector: "itu-t")
    expect(snapshot.set_aside).to eq(
      ["Regional groups", "Regional groups", "Focus Groups", "PLEN",
       "Focus Groups", "Other groups under SG21"],
    )
    expect(units.map { |unit| unit.id.split("/").last })
      .not_to include("plen", "regional-groups", "focus-groups")
    expect(unit_of(units, "SG15").posts.length).to eq(4)
  end

  it "holds the scope the mandate page states, for the period it names" do
    scope = unit_of(units, "SG15").scope.first
    expect(scope.text).to start_with("ITU T Study Group 15 is responsible in")
    expect([scope.period, scope.language]).to eq(["2025-2028", "en"])
    expect([scope.valid.from, scope.valid.to]).to eq(%w[2025 2028])
  end

  it "states the months a focus group page states, at the precision it " \
     "states them" do
    in_operation = unit_of(units, "FG-AIEnergy")
    expect(in_operation.status.map { |a| [a.status, a.period, a.valid.from] })
      .to eq([["active", nil, "2026-10"]])
    expect(in_operation.events.map { |e| [e.type, e.date] })
      .to eq([["formation", "2026-10"]])
    expect(in_operation.parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-t/sg5"])

    completed = unit_of(units, "FG-TBFxG")
    expect(completed.status.map { |a| [a.status, a.valid.from] })
      .to eq([["concluded", "2024-04"]])
    expect(completed.events.map { |e| [e.type, e.date] })
      .to eq([["formation", "2021-12"], ["state-change", "2024-04"]])
  end

  it "states a group related to the sector as active with the certainty of " \
     "an inference, because the page states no status of it" do
    tsag = unit_of(units, "TSAG")
    expect(assignments_of(tsag))
      .to eq([%w[active 2022-2024], %w[active 2025-2028]])
    expect(tsag.status.map(&:certainty)).to all(eq("inferred"))
    expect(tsag.status.map { |assignment| assignment.valid.from })
      .to eq([ITU_AT, ITU_AT])
    expect(tsag.status.map { |assignment| assignment.valid.to }).to all(be_nil)
  end

  it "reads the facts of every record from the page that states them, named " \
     "with its address, the time of the fetch and the digest of what it held" do
    source = unit_of(units, "WP1/15").sources.first
    expect(source.page).to start_with("#{ITU_LISTS}/sgstructure.aspx?Group=15")
    expect(source.at).to eq(ITU_AT)
    expect(source.sha256).to eq(
      Digest::SHA256.hexdigest(
        read_fixture("itu-t-sgstructure-15-2022-2024.html"),
      ),
    )
  end

  it "carries on every fact the page it was read from, so a fact names its " \
     "own reading where the record names several" do
    party = unit_of(units, "WP1/15")
    expect(party.identifiers.first.source.page)
      .to start_with("#{ITU_LISTS}/sgstructure.aspx?Group=15")
    expect(party.parents.first.source.page)
      .to start_with("#{ITU_LISTS}/sgstructure.aspx?Group=15")
    expect(party.names.first.source.page)
      .to start_with("#{ITU_LISTS}/sgstructure.aspx?Group=15")

    merger = units.find do |unit|
      unit.events.any? { |event| event.type == "merger" }
    end
    expect(merger.events.map { |event| event.source.page }.uniq.length)
      .to eq(1)
  end

  it "reports nothing on any record of ITU-T, because the vocabularies hold " \
     "all it states" do
    expect(units.flat_map(&:diagnostics)).to be_empty
  end

  it "reads the kind of a committee from the words its item states before " \
     "what it is about" do
    committee = unit_of(radio_units, "SC")
    expect([committee.kind.concept, committee.kind.shared,
            committee.kind.duration]).to eq(["Special Committee", "committee",
                                             "standing"])
    expect(committee.diagnostics).to be_empty
  end

  it "states the sector as the parent of a disbanded group whose module " \
     "names no study group, held as an organization" do
    parents = unit_of(radio_units, "SC").parents
    expect(parents.length).to eq(1)
    expect(parents.first.unit).to be_nil
    expect(parents.first.organization.ref)
      .to eq("https://relaton.org/orgs/itu-r")
  end

  it "reports a kind no vocabulary holds, and carries it as the page states " \
     "it" do
    page = radios[:disbanded].first
    altered = parser::Page.new(
      url: page.url,
      content: page.content.gsub("Special Committee", "Scrutiny Committee"),
    )
    records = parser.parse(radios.merge(disbanded: [altered]),
                           at: ITU_AT, sector: "itu-r")
    committee = unit_of(records, "SC")
    expect(committee.kind.concept)
      .to eq("Scrutiny Committee on Regulatory/Procedural Matters")
    expect(committee.diagnostics.map(&:to_s).first)
      .to start_with("#{committee.id} kind.concept: kinds v2 ")
  end

  it "reports nothing on any record of either register" do
    expect(units.flat_map(&:diagnostics)).to be_empty
    expect(radio_units.flat_map(&:diagnostics)).to be_empty
  end

  it "reads the ITU-R register from the pages of the sector, and dates its " \
     "assignments by the study period its page states" do
    expect(radio_units.map(&:id)).to all(start_with("https://relaton.org/units/itu-r/"))
    expect(unit_of(radio_units, "SG 5").status.map do |a|
      [a.status, a.period, a.valid.from, a.valid.to]
    end).to eq([["active", "2023-2027", "2023", "2027"]])
    parents = unit_of(radio_units, "WP 5D").parents
    expect(parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-r/sg5"])
    expect(unit_of(radio_units, "WP 5D").identifiers.map do |identifier|
      [identifier.scheme, identifier.notation]
    end).to eq([["itu-r-wp", "WP 5D"]])
  end

  it "states a joint task group as one record with every study group its " \
     "notation names as a parent" do
    joint = unit_of(radio_units, "JTG 1-6-8-9")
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
    task = unit_of(radio_units, "TG 1/5").parents
    expect(task.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-r/sg1"])
    group = unit_of(radio_units, "SG 8").parents
    expect(group.map { |parent| parent.organization&.ref })
      .to eq(["https://relaton.org/orgs/itu-r"])
  end

  it "states a designation the sector used again after it disbanded the unit " \
     "that held it as two units, each with its own register URI carrying the " \
     "year of its first assignment, and each keeping the designation" do
    pair = radio_units.select { |unit| unit.id.include?("/wp-6b-") }
    constituted = pair.find { |unit| unit.id.end_with?("2023") }
    disbanded = pair.find { |unit| unit.id.end_with?("2019") }
    expect(disbanded.id).to eq("https://relaton.org/units/itu-r/wp-6b-2019")
    expect(constituted.id).to eq("https://relaton.org/units/itu-r/wp-6b-2023")
    expect(constituted.identifiers.map(&:notation)).to eq(["WP 6B"])
    expect(disbanded.identifiers.map(&:notation)).to eq(["WP 6B"])
    expect(constituted.status.map { |a| [a.status, a.period] })
      .to eq([["active", "2023-2027"]])
    expect(disbanded.status.map { |a| [a.status, a.period] })
      .to eq([["concluded", nil]])
    expect(disbanded.events.map(&:type)).to eq(["state-change"])
    expect(constituted.events).to be_empty
    expect(constituted.parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-r/sg6"])
    expect(disbanded.parents.map { |parent| parent.unit&.ref })
      .to eq(["https://relaton.org/units/itu-r/sg6"])
  end

  it "concludes every group the Disbanded Groups page names, which it dates " \
     "not, with no period and no validity" do
    %w[TG\ 1/5 TG\ 1/6 TG\ 1/7 TG\ 1/8 TG\ 1/9 TG\ 6/1 TG\ 6/9
       JTG\ 1-6-8-9 WP\ 6E WP\ 6J WP\ 6M WP\ 6P WP\ 6Q WP\ 6S SC
       SG\ 2 SG\ 8].each do |notation|
      expect(unit_of(radio_units, notation).status.map do |assignment|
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
        { index: [indexes.last], structures: [structures[1]],
          histories: pages[:histories] },
        at: ITU_AT, sector: "itu-t", previous: previous,
      )
    end

    it "concludes a unit the snapshot no longer states, with the certainty " \
       "of the inference and the date of the snapshot" do
      concluded = unit_of(snapshot, "Q1/15")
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
            structures[1]] + pages[:histories]).map(&:content).join,
        ),
      )
    end

    it "keeps the assignments of the periods the snapshot did not read again " \
       "and adds the ones it states" do
      expect(assignments_of(unit_of(snapshot, "SG15")))
        .to eq([%w[active 2022-2024], %w[active 2025-2028]])
      expect(unit_of(snapshot, "SG15").sources.map(&:at)).to all(eq(ITU_AT))
    end

    it "states the event of a status the snapshot states differently" do
      merged = unit_of(snapshot, "Study Group 9")
      expect(merged.events.map(&:type)).to eq(%w[merger state-change])
      expect(merged.events.last.date).to eq(ITU_AT)
      expect(assignments_of(merged).last).to eq(["replaced", nil])
    end

    it "concludes a unit once, across the snapshots that keep missing it" do
      again = parser.parse(
        { index: [indexes.last], structures: [structures.last] },
        at: "2026-12-06", sector: "itu-t", previous: snapshot,
      )
      concluded = unit_of(again, "Q1/15")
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
