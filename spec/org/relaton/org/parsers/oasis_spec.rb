require "digest"
require "json"
require "tmpdir"

# The OASIS project committee register on 2026-12-09: 209 posts over three
# pages of the site's WordPress REST API, cut to the whole records that cover
# every shape the register holds. A record states its full name as its title,
# the acronym and the community page its meta holds, the number the site gives
# it, the terms of its status (55 active, 154 completed) and of its kind (68
# technical committees, 11 open projects, 3 technical advisory groups to ISO,
# and 127 records of no stated kind), and the dates the page was published and
# modified, which are the site's own and not the body's. Four records state
# the day their unit closed in the prose of their content; the register dates
# no other fact of a unit. One record states its content completed while the
# taxonomy states it active, and dates nothing: the record states the status
# the taxonomy gives and no event. The two vocabularies are the site's own
# taxonomies, cut to the terms those records state, less the SEO head each
# term carries that the parser reads none of. The register states no chair, no
# roster and no secretariat, and the site publishes the charter links of some
# committees on pages of their own that the register states nothing of.
#
# The previous snapshot is four of the same records as an earlier reading held
# them: three of which it stated active, two of which the later snapshot
# states completed, and one of which the later snapshot does not state.
# Assembled for this spec, not fetched — the API serves the register only as
# it stands.
OASIS_COMMITTEES = "fixtures/oasis-committees.json".freeze
OASIS_COMMITTEES_PREVIOUS = "fixtures/oasis-committees-previous.json".freeze
OASIS_STATUSES = "fixtures/oasis-committee-status.json".freeze
OASIS_TYPES = "fixtures/oasis-project-type.json".freeze
OASIS_FETCHED_AT = "2026-12-09".freeze
OASIS_FETCHED_EARLIER = "2026-11-05".freeze

describe Relaton::Org::Parsers::Oasis do
  def parse(content, at: OASIS_FETCHED_AT, previous: [])
    described_class.parse(
      content, at: at, previous: previous,
               statuses: feed(OASIS_STATUSES), types: feed(OASIS_TYPES)
    )
  end

  # One record of the register as a reading states it, with a vocabulary a
  # spec extends where it reads a record of a shape the fixtures hold none of
  def parse_one(row, statuses: feed(OASIS_STATUSES),
                types: feed(OASIS_TYPES))
    described_class.parse(
      JSON.generate([row]), at: OASIS_FETCHED_AT,
                            statuses: statuses, types: types
    ).first
  end

  def digest_of(path)
    Digest::SHA256.hexdigest(feed(path))
  end

  def status_vocabulary_with(terms)
    JSON.generate(JSON.parse(feed(OASIS_STATUSES)) + terms)
  end

  def type_vocabulary_with(terms)
    JSON.generate(JSON.parse(feed(OASIS_TYPES)) + terms)
  end

  let(:units) { parse(feed(OASIS_COMMITTEES)) }
  let(:sns) { unit_of(units, "13682") }
  let(:prvd) { unit_of(units, "8681") }
  let(:adoption) { unit_of(units, "5375") }
  let(:dated) { units.select { |unit| unit.events.any? }.map(&:id) }

  it "states one record per post of the register" do
    expect(units.length).to eq(17)
    expect(units.map(&:id).uniq.length).to eq(17)
  end

  it "gives each unit the register URI of the number the site gives it" do
    expect(sns.id).to eq("https://relaton.org/units/oasis/13682")
    expect(unit_of(units, "5540").id)
      .to eq("https://relaton.org/units/oasis/5540")
  end

  it "keeps the number as the canonical identifier, with the acronym and the " \
     "community page the meta states" do
    expect(sns.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq(
      [["oasis-rest-id", "13682", true],
       ["oasis-acronym", "SNS TC", nil],
       ["oasis-url", "https://www.oasis-open.org/tc-sns/", nil]],
    )
  end

  it "states no identifier a record does not: an acronym or a page the meta " \
     "writes empty is not stated" do
    expect(unit_of(units, "5540").identifiers.map(&:scheme))
      .to eq(%w[oasis-rest-id oasis-url])
    expect(unit_of(units, "5812").identifiers.map(&:scheme))
      .to eq(%w[oasis-rest-id oasis-acronym])
  end

  it "keeps an identifier whole as the body writes it" do
    expect(unit_of(units, "5379").identifiers.find do |identifier|
      identifier.scheme == "oasis-acronym"
    end.notation).to eq("ACAL (XACML)")
  end

  it "names a unit as the site names it, in English" do
    expect(sns.names.map { |name| [name.language, name.text] }).to eq(
      [["en", "OASIS Single Name Space Technical Committee (SNS)"]],
    )
  end

  it "reads the kind of a unit from the kind vocabulary, through the kinds " \
     "scheme" do
    kinds = units.group_by { |unit| unit.kind&.concept }
      .transform_values(&:length)
    expect(kinds).to eq(
      "Technical Committee" => 5, "Open Project" => 8,
      "Technical Advisory Groups to ISO" => 1, nil => 3
    )
    expect(prvd.kind.scheme).to eq("oasis")
    expect(prvd.kind.source.feed).to eq("oasis-rest-project-type")
  end

  it "maps the kinds of the body through the kinds scheme" do
    scheme = Relaton::Org::Schemes
    expect([scheme.resolve(:kinds, "oasis", "Technical Committee"),
            scheme.duration_of_term("oasis", "Technical Committee")])
      .to eq(["technical-committee", "standing"])
    expect([scheme.resolve(:kinds, "oasis", "Open Project"),
            scheme.duration_of_term("oasis", "Open Project")])
      .to eq(["project", "time-bound"])
    expect([scheme.resolve(:kinds, "oasis",
                           "Technical Advisory Groups to ISO"),
            scheme.duration_of_term("oasis",
                                    "Technical Advisory Groups to ISO")])
      .to eq(["advisory-group", "standing"])
    expect(units.map { |unit| [unit.kind&.shared, unit.kind&.duration] }
      .tally).to eq({ ["technical-committee", "standing"] => 5,
                      ["project", "time-bound"] => 8,
                      ["advisory-group", "standing"] => 1,
                      [nil, nil] => 3 })
  end

  it "states the status the status vocabulary gives a unit, with the " \
     "certainty of a statement, and dates it not" do
    assignment = sns.status.first
    expect([assignment.status, assignment.certainty]).to eq(%w[active stated])
    expect(assignment.valid).to be_nil
    expect(assignment.source.feed).to eq("oasis-rest-committee-status")
    expect(units.map { |unit| unit.status.map(&:status) }.tally)
      .to eq({ %w[active] => 6, %w[concluded] => 11 })
  end

  it "maps the two statuses of the body through the status scheme" do
    scheme = Relaton::Org::Schemes
    expect(scheme.resolve(:status, "oasis", "Active")).to eq("active")
    expect(scheme.resolve(:status, "oasis", "Completed")).to eq("concluded")
  end

  it "states the body itself as the organization over every unit, and holds " \
     "no record of it" do
    expect(units.map do |unit|
      parent = unit.parents.first
      [parent.unit, parent.organization&.ref, parent.organization&.name,
       parent.organization&.abbreviation]
    end).to all(eq([nil, "https://relaton.org/orgs/oasis", "OASIS Open",
                    "OASIS"]))
    expect(units.map { |unit| unit.parents.length }).to all(eq(1))
  end

  it "states the closure a record dates, as an event of the body's own word " \
     "for it" do
    expect(prvd.events.map do |event|
      [event.type, event.date, event.certainty, event.date_certainty]
    end).to eq([["conclusion", "2023-07-14", "stated", "stated"]])
    expect(unit_of(units, "5859").events.first.date).to eq("2021-06-14")
    expect(unit_of(units, "5858").events.first.date).to eq("2025-05-31")
    expect(prvd.events.first.source.feed).to eq("oasis-rest-committee")
    expect(dated.length).to eq(4)
  end

  it "states the body a record names as the one that decided a closure" do
    expect(adoption.events.map do |event|
      [event.type, event.date, event.certainty, event.date_certainty]
    end).to eq([["conclusion", "2020-12-08", "stated", "stated"]])
    expect(adoption.events.first.decided_by.to_yaml).to eq(
      "---\nname: OASIS TC Administration\n",
    )
  end

  it "states no event the register dates not: a record whose content states " \
     "it completed while the taxonomy states it active states the status and " \
     "no event" do
    originbx = unit_of(units, "7098")
    expect(originbx.status.map(&:status)).to eq(%w[active])
    expect(originbx.events).to be_empty
    expect(dated).to eq(
      %w[https://relaton.org/units/oasis/8681
         https://relaton.org/units/oasis/5859
         https://relaton.org/units/oasis/5858
         https://relaton.org/units/oasis/5375],
    )
  end

  it "reads the facts of every record from the register and the two " \
     "vocabularies it was read through, named with the digest of what each " \
     "held" do
    expect(sns.sources.map do |source|
      [source.feed, source.page, source.at, source.sha256]
    end).to eq(
      [["oasis-rest-committee",
        "https://www.oasis-open.org/wp-json/wp/v2/project-committee",
        OASIS_FETCHED_AT, digest_of(OASIS_COMMITTEES)],
       ["oasis-rest-committee-status",
        "https://www.oasis-open.org/wp-json/wp/v2/committee-status",
        OASIS_FETCHED_AT, digest_of(OASIS_STATUSES)],
       ["oasis-rest-project-type",
        "https://www.oasis-open.org/wp-json/wp/v2/project-type",
        OASIS_FETCHED_AT, digest_of(OASIS_TYPES)]],
    )
  end

  it "reports nothing on any record, because the schemes hold all they state" do
    expect(units.flat_map(&:diagnostics)).to be_empty
  end

  it "carries a status no scheme knows and reports it, instead of dropping " \
     "it" do
    row = JSON.parse(feed(OASIS_COMMITTEES)).first
    row["committee-status"] = [999]
    unit = parse_one(row, statuses: status_vocabulary_with(
      [{ "id" => 999, "name" => "Dissolved" }],
    ))
    expect(unit.status.first.status).to eq("Dissolved")
    expect(unit.status.first.certainty).to eq("stated")
    expect(unit.diagnostics.map(&:to_s)).to eq(
      ["#{unit.id} status[0]: \"Dissolved\" is not a shared value of " \
       "status v2"],
    )
  end

  it "carries a kind no scheme knows and reports it" do
    row = JSON.parse(feed(OASIS_COMMITTEES)).first
    row["project-type"] = [999]
    unit = parse_one(row,
                     types: type_vocabulary_with(
                       [{ "id" => 999, "name" => "Moot" }],
                     ))
    expect([unit.kind.concept, unit.kind.shared]).to eq(%w[Moot Moot])
    expect(unit.diagnostics.map(&:to_s)).to eq(
      ["#{unit.id} kind.concept: kinds v4 " \
       "(relaton/org/schemes/kinds.yaml): oasis has no shared value for " \
       "\"Moot\" at #{unit.id}",
       "#{unit.id} kind.shared: \"Moot\" is not a shared value of kinds v4",
       "#{unit.id} kind.duration: nil is not a shared value of kinds v4"],
    )
  end

  describe "a snapshot read against the previous one" do
    let(:previous) do
      parse(feed(OASIS_COMMITTEES_PREVIOUS), at: OASIS_FETCHED_EARLIER)
    end
    let(:snapshot) { parse(feed(OASIS_COMMITTEES), previous: previous) }

    it "states one record for each unit of the two snapshots" do
      expect(previous.length).to eq(4)
      expect(snapshot.length).to eq(18)
    end

    it "keeps the status the register held, adds the one it states now, and " \
       "states the event of the change the two state" do
      brsp = unit_of(snapshot, "5411")
      event = brsp.events.last
      expect(brsp.status.map(&:status)).to eq(%w[active concluded])
      expect(brsp.status.map(&:certainty)).to eq(%w[stated stated])
      expect([event.type, event.date, event.certainty, event.date_certainty])
        .to eq(["conclusion", OASIS_FETCHED_AT, "stated", "inferred"])
      expect(event.decision.identifier).to eq(
        "previous sha256:#{digest_of(OASIS_COMMITTEES_PREVIOUS)}; " \
        "current sha256:#{digest_of(OASIS_COMMITTEES)}",
      )
      expect(event.decision.ref)
        .to eq("https://www.oasis-open.org/wp-json/wp/v2/project-committee")
    end

    it "adds no event of a change the record states itself, nor twice the " \
       "event the register held" do
      odf = unit_of(snapshot, "5859")
      expect(odf.status.map(&:status)).to eq(%w[active concluded])
      expect(odf.events.map { |event| [event.type, event.date] })
        .to eq([["conclusion", "2021-06-14"]])
    end

    it "concludes a unit the snapshot no longer states, with the certainty " \
       "of the inference" do
      concluded = unit_of(snapshot, "5403")
      event = concluded.events.last
      expect(concluded.status.map(&:status)).to eq(%w[active concluded])
      expect(concluded.status.last.certainty).to eq("inferred")
      expect(concluded.status.last.valid.from).to eq(OASIS_FETCHED_AT)
      expect([event.type, event.date, event.certainty, event.date_certainty])
        .to eq(["conclusion", OASIS_FETCHED_AT, "inferred", "inferred"])
      expect(concluded.sources.map { |source| [source.feed, source.at] })
        .to eq([["oasis-rest-committee", OASIS_FETCHED_EARLIER],
                ["oasis-rest-committee-status", OASIS_FETCHED_EARLIER],
                ["oasis-rest-project-type", OASIS_FETCHED_EARLIER],
                ["oasis-rest-committee", OASIS_FETCHED_AT]])
    end

    it "keeps a unit the two snapshots state alike, and states no event of a " \
       "status that did not change" do
      carried = unit_of(snapshot, "13682")
      expect(carried.status.map(&:status)).to eq(%w[active])
      expect(carried.events).to be_empty
    end

    it "concludes a unit once, across the snapshots that keep missing it" do
      again = parse(feed(OASIS_COMMITTEES), at: "2026-12-10",
                                            previous: snapshot)
      concluded = unit_of(again, "5403")
      expect(concluded.events.map(&:type)).to eq(%w[conclusion])
      expect(concluded.status.map(&:status)).to eq(%w[active concluded])
      expect(concluded.sources.map(&:at))
        .to eq(([OASIS_FETCHED_EARLIER] * 3) + [OASIS_FETCHED_AT])
    end

    it "adds no event the reading already stated" do
      again = parse(feed(OASIS_COMMITTEES), previous: units)
      expect(again.length).to eq(17)
      expect(again.count { |unit| unit.events.any? }).to eq(4)
      expect(again.all? { |unit| unit.events.length < 2 }).to be(true)
    end

    it "reports nothing on any record of the two snapshots" do
      expect(snapshot.flat_map(&:diagnostics)).to be_empty
    end
  end

  describe "the register it writes" do
    it "writes one YAML file per unit, named by the number the site gives " \
       "it, that reads back as the record" do
      Dir.mktmpdir do |dir|
        paths = described_class.write(units, dir)
        expect(paths.map { |path| File.basename(path) }).to eq(
          %w[13682.yaml 11736.yaml 7098.yaml 5844.yaml 8681.yaml 5859.yaml
             5858.yaml 7871.yaml 5812.yaml 5540.yaml 5539.yaml 5932.yaml
             5379.yaml 5407.yaml 5411.yaml 5400.yaml 5375.yaml],
        )
        read = Relaton::Org::Unit.from_yaml(File.read(paths.first))
        expect(read.to_yaml).to eq(sns.to_yaml)
      end
    end
  end
end
