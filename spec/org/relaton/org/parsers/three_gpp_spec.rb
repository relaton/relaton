require "digest"
require "json"
require "tmpdir"

# The 3GPP site on 2026-12-06 (relaton/org-units-research 3gpp.md sections 3
# to 6), each page as the rows it states: the groups page with the three TSGs
# and the sixteen working groups and ad hoc groups under them, the page of the
# Project Coordination Group, the page of the Mobile Competence Centre, and the
# page of the closed groups with the thirteen groups it lists and the closure
# it states for five of them. The histories of officials are those of RAN 2,
# TSG CN, TSG T and RAN AH1, with every term each page states; a group whose
# history is not among them holds no post.
#
# The pages are HTML tables and page-builder markup the site serializes no other
# way, so the fixtures hold the rows the pages show: a row per group with the
# acronym the list of its TSG states, the title the page gives it, the kind,
# the TSG it is under, the code its officials page names it by and the key of
# the URL of that page; and a row per officer with the position, the date of
# the election, the date the term ended or "(current)", the name, the
# organization, the 3GPP OP and the remarks, as the page prints them.
THREE_GPP_GROUPS = "fixtures/3gpp-groups.json".freeze
THREE_GPP_PCG = "fixtures/3gpp-pcg.json".freeze
THREE_GPP_MCC = "fixtures/3gpp-mcc.json".freeze
THREE_GPP_CLOSED = "fixtures/3gpp-closed-groups.json".freeze
THREE_GPP_HISTORIES = %w[
  fixtures/3gpp-officials-R2.json
  fixtures/3gpp-officials-NP.json
  fixtures/3gpp-officials-TP.json
  fixtures/3gpp-officials-Ritu.json
].freeze
THREE_GPP_FETCHED_AT = "2026-12-06".freeze
THREE_GPP_FETCHED_EARLIER = "2020-01-31".freeze

THREE_GPP_ACRONYMS = %w[
  RAN RAN1 RAN2 RAN3 RAN4 RAN5 RAN\ AH1 SA SA1 SA2 SA3 SA4 SA5 SA6 CT CT1 CT3
  CT4 CT6 PCG MCC CN CN1 CN2 CN3 CN4 CN5 CT5 GERAN RAN6 T T1 T2 T3
].freeze

describe Relaton::Org::Parsers::ThreeGpp do
  # The helpers of this spec alone, as instance methods: a top-level method of
  # a spec file is a private method of Object for the whole process, and two
  # spec files that define one name collide when the suite runs in one process
  def contents_of(*paths)
    paths.map { |path| feed(path) }
  end

  def parse(pages = pages_of_the_reading,
            at: THREE_GPP_FETCHED_AT,
            officials: contents_of(*THREE_GPP_HISTORIES), previous: [])
    Relaton::Org::Parsers::ThreeGpp.parse(pages, at: at, officials: officials,
                                                 previous: previous)
  end

  def pages_of_the_reading
    contents_of(THREE_GPP_GROUPS, THREE_GPP_PCG, THREE_GPP_MCC,
                THREE_GPP_CLOSED)
  end

  # A unit by the acronym the site gives it, which no identifier of a working
  # group, of the board or of the secretariat holds
  def unit_by_acronym(units, acronym)
    units.find { |unit| unit.abbreviations.first.text == acronym }
  end

  def unit_uri_of(acronym)
    "https://relaton.org/units/3gpp/#{acronym}"
  end

  # The pages as a reading before the closure of WG RAN6 held them: the group
  # is on the groups page with no closure, and the page of the closed groups
  # does not list it. The page itself dates that closure at June 2020.
  def pages_before_ran6_closed
    [groups_page_with_ran6] + contents_of(THREE_GPP_PCG, THREE_GPP_MCC) +
      [closed_page_without_ran6]
  end

  def groups_page_with_ran6
    groups = JSON.parse(feed(THREE_GPP_GROUPS))
    groups["groups"] = groups["groups"] + [ran6_row.except("closure")]
    JSON.generate(groups)
  end

  def closed_page_without_ran6
    closed = JSON.parse(feed(THREE_GPP_CLOSED))
    closed["groups"] = closed["groups"].reject { |row| row == ran6_row }
    JSON.generate(closed)
  end

  def ran6_row
    JSON.parse(feed(THREE_GPP_CLOSED))["groups"].find do |row|
      row["acronym"] == "RAN6"
    end
  end

  # The pages of a reading that does not state the ad hoc group of TSG RAN
  def pages_without_ran_ah1
    groups = JSON.parse(feed(THREE_GPP_GROUPS))
    groups["groups"] = groups["groups"].reject do |row|
      row["acronym"] == "RAN AH1"
    end
    pages = contents_of(THREE_GPP_PCG, THREE_GPP_MCC, THREE_GPP_CLOSED)
    [JSON.generate(groups)] + pages
  end
  let(:units) { parse }
  let(:ran2) { unit_by_acronym(units, "RAN2") }

  it "states one record per unit the pages list" do
    expect(units.length).to eq(34)
    expect(units.map(&:id).uniq.length).to eq(34)
  end

  it "gives each unit the register URI of the acronym the site gives it, and " \
     "encodes the one acronym the site writes with a space" do
    expect(units.map(&:id)).to eq(
      %w[RAN RAN1 RAN2 RAN3 RAN4 RAN5 RAN%20AH1 SA SA1 SA2 SA3 SA4 SA5 SA6 CT
         CT1 CT3 CT4 CT6 PCG MCC CN CN1 CN2 CN3 CN4 CN5 CT5 GERAN RAN6 T T1 T2
         T3].map { |acronym| unit_uri_of(acronym) },
    )
    expect(THREE_GPP_ACRONYMS.length).to eq(34)
  end

  it "resolves the kind of every unit through the kinds scheme, from the " \
     "term the site uses for it, with the duration the term states where it " \
     "states one and the duration of the concept otherwise" do
    expect(units.map do |unit|
      [unit.kind.concept, unit.kind.shared, unit.kind.duration]
    end.uniq).to eq(
      [
        ["Technical Specification Group", "technical-committee", "standing"],
        ["Working Group", "working-group", "standing"],
        ["Ad hoc group", "ad-hoc-group", "time-bound"],
        ["Project Coordination Group", "board", "standing"],
        ["Mobile Competence Centre", "secretariat", "standing"],
      ],
    )
    expect(Relaton::Org::Schemes.resolve(:kinds, "3gpp", "Sub Working Group"))
      .to eq("task-group")
  end

  it "keeps the code its officials page names the group by and the key of " \
     "the URL of that page as identifiers, neither canonical, because the " \
     "identifier schemes name none of theirs canonical" do
    expect(ran2.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq([["3gpp-wg-code", "R2", nil],
                ["3gpp-url-code", "TSG-WG--R2", nil]])
  end

  it "holds the acronym of a TSG as an identifier too, which the identifier " \
     "schemes hold, and no acronym of a working group, of the board or of " \
     "the secretariat, which none of them holds" do
    expect(unit_by_acronym(units, "RAN").identifiers.map do |identifier|
      [identifier.scheme, identifier.notation]
    end).to eq([%w[3gpp-tsg RAN], %w[3gpp-wg-code RP],
                %w[3gpp-url-code TSG-WG--RP]])
    expect(unit_by_acronym(units, "PCG").identifiers.map(&:notation))
      .to eq(%w[PCG TSG-WG--PCG])
    expect(unit_by_acronym(units, "MCC").identifiers).to be_empty
  end

  it "names a unit as its page titles it, in English, and keeps the acronym " \
     "the site gives it as its abbreviation" do
    expect(ran2.names.map { |name| [name.language, name.text] })
      .to eq([["en", "Radio layer 2 and Radio layer 3 Radio Resource Control"]])
    expect(ran2.abbreviations.map(&:text)).to eq(["RAN2"])
    expect(unit_by_acronym(units, "CN").names.map(&:text))
      .to eq(["Core Network (CN)"])
  end

  it "states the chain of a working group: its TSG as a unit, and the body " \
     "itself as an organization over a TSG, the board and the secretariat" do
    expect(ran2.parents.map { |parent| parent.unit.ref })
      .to eq(["https://relaton.org/units/3gpp/RAN"])
    cn1 = unit_by_acronym(units, "CN1")
    expect(cn1.parents.map { |parent| parent.unit.ref })
      .to eq([unit_uri_of("CN")])
    %w[RAN SA CT PCG MCC].each do |acronym|
      parents = unit_by_acronym(units, acronym).parents
      expect(parents.map(&:unit)).to all(be_nil)
      expect(parents.map { |parent| parent.organization.ref })
        .to eq(["https://relaton.org/orgs/3gpp"])
    end
  end

  it "states a unit the pages list as at work active, dated by nothing the " \
     "pages date not, and read from the page that lists it" do
    expect(statuses_of(ran2)).to eq(["active"])
    assignment = ran2.status.first
    expect([assignment.valid, assignment.certainty, assignment.source.feed])
      .to eq([nil, "stated", "3gpp-groups-page"])
    expect(assignment.source.page).to eq("https://www.3gpp.org/3gpp-groups")
    expect(statuses_of(unit_by_acronym(units, "PCG"))).to eq(["active"])
  end

  it "states TSG CN concluded from the word the page of the closed groups " \
     "states, with the transfer of its work to every working group of TSG CT " \
     "the reading holds, because the page names them as the new TSG CT " \
     "working groups and none of them" do
    cn = unit_by_acronym(units, "CN")
    expect(statuses_of(cn)).to eq(["concluded"])
    expect([cn.status.first.valid.from, cn.status.first.certainty])
      .to eq(["2005-03", "stated"])
    expect(cn.status.first.source.page)
      .to eq("https://www.3gpp.org/3gpp-groups/closed-groups")
    expect(cn.events.map do |event|
      [event.type, event.date, event.certainty, event.decided_by,
       event.decision]
    end).to eq([["transfer-of-work", "2005-03", "stated", nil, nil]])
    expect(cn.events.first.successors.map(&:ref))
      .to eq(%w[CT1 CT3 CT4 CT6 CT5].map { |acronym| unit_uri_of(acronym) })
  end

  it "names the successors the page of a closed group states by name" do
    t = unit_by_acronym(units, "T")
    expect(t.events.first.successors.map(&:ref))
      .to eq(%w[RAN CT RAN5].map { |acronym| unit_uri_of(acronym) })
    expect(unit_by_acronym(units, "GERAN").events.first.successors.map(&:ref))
      .to eq(%w[RAN6 RAN5].map { |acronym| unit_uri_of(acronym) })
    expect(unit_by_acronym(units, "RAN6").events.first.date).to eq("2020-06")
  end

  it "states a closed group the page dates no closure of as concluded from " \
     "no date, with the event of its closure undated" do
    ct5 = unit_by_acronym(units, "CT5")
    expect(statuses_of(ct5)).to eq(["concluded"])
    expect(ct5.status.first.valid).to be_nil
    expect([ct5.events.first.type, ct5.events.first.date])
      .to eq(["transfer-of-work", nil])
    expect(unit_by_acronym(units, "CN1").events).to be_empty
    expect(statuses_of(unit_by_acronym(units, "CN1"))).to eq(["concluded"])
  end

  it "holds every officer the history of a group states as a post, with the " \
     "role the member_roles scheme gives the position the page states" do
    expect(ran2.posts.map(&:role).tally)
      .to eq("convener" => 2, "chair" => 12, "vice-chair" => 28,
             "secretary" => 9)
    expect(ran2.posts.map { |post| post.holder.name }.uniq.length).to eq(27)
    expect(ran2.posts.map { |post| post.holder.ref }.uniq).to eq([nil])
  end

  it "dates the term of a post from the two dates the page states" do
    expect(ran2.posts.first(3).map do |post|
      [post.role, post.holder.name, post.term.from, post.term.to]
    end).to eq(
      [
        ["convener", "FAUCONNIER, Denis", "1998-12-07", "1999-03-08"],
        ["convener", "FAUCONNIER, Denis", "2005-03-11", "2005-09-02"],
        ["chair", "FAUCONNIER, Denis", "2001-02-19", "2003-02-17"],
      ],
    )
  end

  it "writes (current) as an open end: the term of the officers in office " \
     "runs to no end the page states" do
    expect(ran2.posts.reject { |post| post.term.to }.map do |post|
      [post.role, post.holder.name, post.term.from]
    end).to eq(
      [
        ["chair", "PANI, Diana", "2025-08-30"],
        ["vice-chair", "ZENG, Erlin", "2025-08-30"],
        ["vice-chair", "JEONG, Kyeongin", "2025-08-30"],
        ["secretary", "KIM, Kihun", "2026-08-04"],
      ],
    )
    expect(ran2.posts.map { |post| post.term.from }.uniq.length).to eq(25)
  end

  it "keeps the officers of a closed group, with the terms that end at its " \
     "closure" do
    cn = unit_by_acronym(units, "CN")
    expect(cn.posts.map(&:role).tally)
      .to eq("convener" => 1, "chair" => 3, "vice-chair" => 7, "secretary" => 2)
    expect(cn.posts.map { |post| post.term.to }.max).to eq("2005-03-11")
    expect(cn.posts.select { |post| post.term.to.nil? }).to be_empty
    expect(unit_by_acronym(units, "T").posts.length).to eq(12)
    expect(unit_by_acronym(units, "RAN AH1").posts.map(&:role).tally)
      .to eq("convener" => 4, "secretary" => 2)
  end

  it "holds no post for a group whose history of officials was not read" do
    expect(unit_by_acronym(units, "RAN").posts).to be_empty
    expect(unit_by_acronym(units, "PCG").posts).to be_empty
    expect(unit_by_acronym(units, "CN5").posts).to be_empty
  end

  it "reads the facts of every record from the pages, named with the digest " \
     "of what each held" do
    expect(ran2.sources.map do |source|
      [source.feed, source.page, source.at, source.sha256]
    end).to eq(
      [
        ["3gpp-groups-page", "https://www.3gpp.org/3gpp-groups",
         THREE_GPP_FETCHED_AT, Digest::SHA256.hexdigest(feed(THREE_GPP_GROUPS))],
        ["3gpp-officials-history",
         "https://www.3gpp.org/dynareport?code=TSG-WG--R2--officialsHistory.htm",
         THREE_GPP_FETCHED_AT,
         Digest::SHA256.hexdigest(feed("fixtures/3gpp-officials-R2.json"))],
      ],
    )
    ran1 = unit_by_acronym(units, "RAN1")
    expect(ran1.sources.map(&:feed)).to eq(["3gpp-groups-page"])
    expect(unit_by_acronym(units, "PCG").sources.first.page)
      .to eq("https://www.3gpp.org/about-us/project-coordination-group")
    expect(unit_by_acronym(units, "MCC").sources.length).to eq(1)
  end

  it "reports nothing on any record, because the schemes hold every kind, " \
     "status, role and event type the pages state" do
    expect(units.flat_map(&:diagnostics)).to be_empty
    expect(ran2.kind.to_yaml).to eq(
      "---\nscheme: 3gpp\nconcept: Working Group\nshared: working-group\n" \
      "duration: standing\n",
    )
  end

  it "carries a position no scheme knows and reports it, instead of dropping " \
     "the post" do
    history = JSON.parse(feed("fixtures/3gpp-officials-Ritu.json"))
    history["officials"].first["position"] = "Chairman"
    histories = contents_of(*THREE_GPP_HISTORIES.grep_v(/Ritu/))
    unit = parse(officials: histories + [JSON.generate(history)])
      .find { |candidate| candidate.id.end_with?("RAN%20AH1") }
    expect(unit.posts.first.role).to eq("Chairman")
    expect(unit.diagnostics.map(&:to_s)).to eq(
      ["#{unit.id} posts[0]: \"Chairman\" is not a shared value of " \
       "member_roles v3"],
    )
  end

  it "carries a status word no scheme knows and reports it" do
    closed = JSON.parse(feed(THREE_GPP_CLOSED))
    closed["status"] = "Disbanded"
    pages = contents_of(THREE_GPP_GROUPS, THREE_GPP_PCG, THREE_GPP_MCC) +
      [JSON.generate(closed)]
    unit = parse(pages, officials: [])
      .find { |candidate| candidate.id.end_with?("CN1") }
    expect(unit.status.first.status).to eq("Disbanded")
    expect(unit.diagnostics.map(&:to_s)).to eq(
      ["#{unit.id} status[0]: \"Disbanded\" is not a shared value of " \
       "status v2"],
    )
  end

  describe "a snapshot read against the previous one" do
    let(:previous) do
      pages = pages_before_ran6_closed
      parse(pages, at: THREE_GPP_FETCHED_EARLIER, officials: [])
    end
    let(:snapshot) { parse(previous: previous) }

    it "states one record for each unit of the two readings" do
      expect(previous.length).to eq(34)
      expect(snapshot.length).to eq(34)
    end

    it "keeps the assignment the register held of a group the reading states " \
       "as closed, and adds the one and the event the reading states" do
      ran6 = unit_by_acronym(snapshot, "RAN6")
      expect(statuses_of(ran6)).to eq(%w[active concluded])
      expect([ran6.status.first.valid, ran6.status.first.certainty])
        .to eq([nil, "stated"])
      expect([ran6.status.last.valid.from, ran6.status.last.certainty])
        .to eq(["2020-06", "stated"])
      expect(ran6.events.map(&:type)).to eq(["transfer-of-work"])
      expect(ran6.sources.map(&:at)).to all(eq(THREE_GPP_FETCHED_AT))
    end

    it "adds nothing to a unit whose status the reading states as the " \
       "register already held it" do
      cn = unit_by_acronym(snapshot, "CN")
      expect(statuses_of(cn)).to eq(["concluded"])
      expect(cn.events.map(&:type)).to eq(["transfer-of-work"])
      expect(cn.sources.map(&:at)).to all(eq(THREE_GPP_FETCHED_AT))
    end

    it "concludes a unit the reading no longer states, with the certainty of " \
       "the inference and the pair of snapshots it is read from" do
      dropped = parse(pages_without_ran_ah1, previous: previous)
      ah1 = unit_by_acronym(dropped, "RAN AH1")
      expect(statuses_of(ah1)).to eq(%w[active concluded])
      expect(ah1.status.last.valid.from).to eq(THREE_GPP_FETCHED_AT)
      event = ah1.events.last
      expect([event.type, event.date, event.certainty])
        .to eq(["conclusion", THREE_GPP_FETCHED_AT, "inferred"])
      expect(event.decision.ref).to eq("https://www.3gpp.org/3gpp-groups")
      earlier = Digest::SHA256.hexdigest(pages_before_ran6_closed.first)
      expect(event.decision.identifier).to start_with(
        "previous sha256:#{earlier}; current sha256:",
      )
      expect(ah1.sources.map(&:at))
        .to eq([THREE_GPP_FETCHED_EARLIER, THREE_GPP_FETCHED_AT])
    end

    it "concludes a unit once, across the readings that keep missing it" do
      once = parse(pages_without_ran_ah1, previous: previous)
      again = parse(pages_without_ran_ah1, at: "2026-12-07", previous: once)
      ah1 = unit_by_acronym(again, "RAN AH1")
      expect(statuses_of(ah1)).to eq(%w[active concluded])
      expect(ah1.events.map(&:type)).to eq(["conclusion"])
      expect(ah1.sources.map(&:at))
        .to eq([THREE_GPP_FETCHED_EARLIER, THREE_GPP_FETCHED_AT])
    end

    it "reports nothing on any record of the two readings" do
      expect(snapshot.flat_map(&:diagnostics)).to be_empty
    end
  end

  describe "the register it writes" do
    it "writes one YAML file per unit, named by the acronym the site gives " \
       "it, that reads back as the record" do
      Dir.mktmpdir do |dir|
        paths = described_class.write(units, dir)
        expect(paths.map { |path| File.basename(path) }).to eq(
          THREE_GPP_ACRONYMS.map { |acronym| "#{acronym}.yaml" },
        )
        read = Relaton::Org::Unit.from_yaml(File.read(paths.first))
        expect(read.to_yaml).to eq(units.first.to_yaml)
      end
    end
  end
end
