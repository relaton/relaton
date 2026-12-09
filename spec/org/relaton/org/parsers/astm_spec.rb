require "digest"
require "tmpdir"

# The register of technical committees on 2026-12-09, cut to the pages that
# cover every shape the site holds. The listing states four committees: the
# first committee ASTM formed, a committee whose page is not among the pages
# read, the committee of the additive manufacturing work, and a joint
# committee whose name states another committee on. The committee pages state
# the two shapes the site renders an overview in: one with the year formed in
# a field of its own beside the title, and one in prose. The scope pages state
# the two shapes a scope is rendered in: a paragraph and a plain block. The
# subcommittee listing states a subcommittee of a committee, one of a
# subcommittee, an executive and a United States Technical Advisory Group, and
# the page of one subcommittee states the standards under its jurisdiction.
#
# The previous snapshot is the same listing with E18 in it, which the listing
# read no longer states, and which the pair of snapshots therefore concludes.
ASTM_LISTING = "fixtures/astm-committee-all.html".freeze
ASTM_PREVIOUS = "fixtures/astm-committee-all-previous.html".freeze
ASTM_COMMITTEE_A01 = "fixtures/astm-committee-a01.html".freeze
ASTM_SCOPE_A01 = "fixtures/astm-scope-a01.html".freeze
ASTM_COMMITTEE_F42 = "fixtures/astm-committee-f42.html".freeze
ASTM_SCOPE_F42 = "fixtures/astm-scope-f42.html".freeze
ASTM_SUBCOMMITTEES_F42 = "fixtures/astm-subcommittee-f42.html".freeze
ASTM_JURISDICTION_F420701 =
  "fixtures/astm-jurisdiction-f420701.html".freeze
ASTM_AT = "2026-12-09T00:00:00Z".freeze
ASTM_EARLIER = "2026-11-09T00:00:00Z".freeze
ASTM_BASE = "https://www.astm.org/membership-participation/" \
            "technical-committees".freeze

describe Relaton::Org::Parsers::Astm do
  def astm_page(fixture, path = "")
    url = "#{ASTM_BASE}#{path}"
    Relaton::Org::Parsers::Astm::Page.new(url: url, content: feed(fixture))
  end

  def pages(listing: ASTM_LISTING)
    [
      astm_page(listing, "/committee-all"),
      astm_page(ASTM_COMMITTEE_A01, "/committee-a01"),
      astm_page(ASTM_SCOPE_A01, "/committee-a01/scope-a01"),
      astm_page(ASTM_COMMITTEE_F42, "/committee-f42"),
      astm_page(ASTM_SCOPE_F42, "/committee-f42/scope-f42"),
      astm_page(ASTM_SUBCOMMITTEES_F42, "/committee-f42/subcommittee-f42"),
      astm_page(ASTM_JURISDICTION_F420701,
                "/committee-f42/subcommittee-f42/jurisdiction-f420701"),
    ]
  end

  def parse(pages: self.pages, at: ASTM_AT, previous: [])
    Relaton::Org::Parsers::Astm.parse(pages, at: at, previous: previous)
  end

  let(:units) { parse }
  let(:committee) { unit_of(units, "F42") }
  let(:subcommittee) { unit_of(units, "F42.07.01") }

  it "states one record per unit the pages state" do
    expect(units.length).to eq(11)
    expect(units.map(&:id).uniq.length).to eq(11)
  end

  it "gives each unit the register URI of the designation ASTM gives it" do
    expect(units.map(&:id)).to eq(
      %w[a01 e35 f42 j01 f42.01 f42.05 f42.05.01 f42.07 f42.07.01 f42.90
         f42.95].map { |slug| "https://relaton.org/units/astm/#{slug}" },
    )
  end

  it "reads the kind of each unit through the kinds scheme" do
    expect(units.map do |unit|
      [unit.identifiers.first.notation, unit.kind.concept, unit.kind.shared,
       unit.kind.duration]
    end).to eq(
      [
        ["A01", "Technical Committee", "technical-committee", "standing"],
        ["E35", "Technical Committee", "technical-committee", "standing"],
        ["F42", "Technical Committee", "technical-committee", "standing"],
        ["J01", "Technical Committee", "technical-committee", "standing"],
        ["F42.01", "Subcommittee", "subcommittee", "standing"],
        ["F42.05", "Subcommittee", "subcommittee", "standing"],
        ["F42.05.01", "Subcommittee", "subcommittee", "standing"],
        ["F42.07", "Subcommittee", "subcommittee", "standing"],
        ["F42.07.01", "Subcommittee", "subcommittee", "standing"],
        ["F42.90", "Subcommittee", "subcommittee", "standing"],
        ["F42.95", "Subcommittee", "subcommittee", "standing"],
      ],
    )
  end

  it "resolves every kind the site states through the kinds scheme" do
    Relaton::Org::Parsers::Astm::TERMS.each_value do |term|
      expect(Relaton::Org::Schemes.known?(:kinds, "astm", term)).to be(true)
    end
  end

  it "keeps the designation ASTM gives the unit as the canonical identifier" do
    expect(committee.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq([["astm-designation", "F42", true]])
  end

  it "names a unit in English as the listing states it" do
    expect(units.map do |unit|
      [unit.identifiers.first.notation, unit.names.map(&:text)]
    end).to eq(
      [
        ["A01", ["Steel, Stainless Steel and Related Alloys"]],
        ["E35", ["Pesticides, Antimicrobials, and Alternative Control Agents"]],
        ["F42", ["Additive Manufacturing Technologies"]],
        ["J01", ["Joint ASTM/NACE Committee on Corrosion"]],
        ["F42.01", ["Test Methods"]],
        ["F42.05", ["Materials and Processes"]],
        ["F42.05.01", ["Metals"]],
        ["F42.07", ["Applications"]],
        ["F42.07.01", ["Aviation"]],
        ["F42.90", ["Executive"]],
        ["F42.95", ["US TAG to ISO TC 261"]],
      ],
    )
  end

  it "states a unit the listing states active, with where it was read" do
    assignment = committee.status.first
    expect([assignment.status, assignment.certainty, assignment.valid])
      .to eq(["active", "stated", nil])
    expect([assignment.source.feed, assignment.source.at]).to eq(
      ["astm-committee-listing", ASTM_AT],
    )
    expect(subcommittee.status.first.source.feed)
      .to eq("astm-subcommittee-listing")
  end

  it "states the unit the designation makes a subcommittee a unit of" do
    expect(units.map do |unit|
      notation = unit.identifiers.first.notation
      [notation, unit.parents.map { |parent| parent.unit.ref }]
    end).to eq(
      [
        ["A01", []],
        ["E35", []],
        ["F42", []],
        ["J01", []],
        ["F42.01", ["https://relaton.org/units/astm/f42"]],
        ["F42.05", ["https://relaton.org/units/astm/f42"]],
        ["F42.05.01", ["https://relaton.org/units/astm/f42.05"]],
        ["F42.07", ["https://relaton.org/units/astm/f42"]],
        ["F42.07.01", ["https://relaton.org/units/astm/f42.07"]],
        ["F42.90", ["https://relaton.org/units/astm/f42"]],
        ["F42.95", ["https://relaton.org/units/astm/f42"]],
      ],
    )
    expect(units.flat_map(&:parents).map(&:organization)).to all(be_nil)
  end

  it "reads the scope from the page the committee page links to, with the " \
     "page as its source" do
    expect(committee.scope.map { |scope| [scope.language, scope.text] })
      .to eq([["en", "The promotion of knowledge, stimulation of research " \
                     "and implementation of technology through the " \
                     "development of standards for additive manufacturing " \
                     "technologies. The work of this Committee will be " \
                     "coordinated with other ASTM technical committees and " \
                     "other national and international organizations having " \
                     "mutual or related interests."]])
    expect(committee.scope.first.source.feed).to eq("astm-committee-scope")
    expect(committee.scope.first.source.page).to eq(
      "#{ASTM_BASE}/committee-f42/scope-f42",
    )
    expect(unit_of(units, "A01").scope.first.text).to eq(
      "The promotion of knowledge, the stimulation of research, and the " \
      "development of specifications, test methods, terminology, and other " \
      "types of standards relating to cast or wrought steels, stainless " \
      "steels and related alloys and ferrous alloys. Areas of Interest: The " \
      "Committee's interest includes the following materials: carbon and " \
      "alloy steels, tool steels, tin mill products, corrosion and " \
      "heat-resistant alloys, super-strength alloys, and clad steels. The " \
      "Committee, unless specifically requested by the Chairman, Staff " \
      "Manager, or the majority of the A01 membership, will not consider " \
      "standards on subjects within the jurisdiction of other " \
      "standardization bodies.",
    )
    expect(unit_of(units, "E35").scope).to be_empty
  end

  it "states the year a committee page states the unit was formed in" do
    event = committee.events.first
    expect([event.type, event.date, event.certainty, event.date_certainty])
      .to eq(["formation", "2009", "stated", "stated"])
    expect(event.source.feed).to eq("astm-committee-page")
    expect(event.source.page).to eq("#{ASTM_BASE}/committee-f42")
    expect(unit_of(units, "A01").events.map(&:date)).to eq(["1898"])
    expect(unit_of(units, "E35").events).to be_empty
  end

  it "names every page a unit was read from, with its digest" do
    expect(committee.sources.map { |source| [source.feed, source.page] })
      .to eq(
        [
          ["astm-committee-listing", "#{ASTM_BASE}/committee-all"],
          ["astm-committee-page", "#{ASTM_BASE}/committee-f42"],
          ["astm-committee-scope", "#{ASTM_BASE}/committee-f42/scope-f42"],
        ],
      )
    expect(committee.sources.map(&:sha256)).to eq(
      [ASTM_LISTING, ASTM_COMMITTEE_F42, ASTM_SCOPE_F42]
        .map { |fixture| Digest::SHA256.hexdigest(feed(fixture)) },
    )
    expect(subcommittee.sources.map(&:feed)).to eq(
      ["astm-subcommittee-listing", "astm-subcommittee-page"],
    )
    expect(unit_of(units, "E35").sources.map(&:feed))
      .to eq(["astm-committee-listing"])
  end

  it "states no person: the staff manager a page names is not read" do
    expect(units.flat_map(&:posts)).to be_empty
    expect(units.flat_map(&:contacts)).to be_empty
    expect(units.map(&:to_yaml).join).not_to include("Shanahan")
  end

  it "reports nothing a scheme does not support" do
    expect(units.flat_map(&:diagnostics)).to be_empty
  end

  it "follows the links the pages state to the pages of a reading, and " \
     "never the officers page" do
    listing = astm_page(ASTM_LISTING, "/committee-all")
    expect(described_class.committee_pages_in(listing)).to eq(
      %w[a01 e35 f42 j01].map { |slug| "#{ASTM_BASE}/committee-#{slug}" },
    )
    links = described_class.links_in(astm_page(ASTM_COMMITTEE_F42,
                                               "/committee-f42"))
    expect(links).to eq(
      scope: "#{ASTM_BASE}/committee-f42/scope-f42",
      subcommittees: "#{ASTM_BASE}/committee-f42/subcommittee-f42",
    )
    expect(links.values).not_to include(
      "#{ASTM_BASE}/committee-f42/officers-f42",
    )
  end

  describe "a snapshot read against the previous one" do
    let(:previous) do
      parse(pages: [astm_page(ASTM_PREVIOUS, "/committee-all")],
            at: ASTM_EARLIER)
    end
    let(:snapshot) { parse(previous: previous) }

    it "states one record for each unit of the two readings" do
      expect(snapshot.length).to eq(12)
    end

    it "concludes a unit the listing no longer states, with the certainty " \
       "of the inference" do
      concluded = unit_of(snapshot, "E18")
      event = concluded.events.last
      expect(statuses_of(concluded)).to eq(%w[active concluded])
      expect(concluded.status.map(&:certainty)).to eq(%w[stated inferred])
      expect([event.type, event.date, event.certainty, event.date_certainty])
        .to eq(["conclusion", ASTM_AT, "inferred", "inferred"])
      expect(event.decision.identifier).to eq(
        "previous sha256:#{Digest::SHA256.hexdigest(feed(ASTM_PREVIOUS))}; " \
        "current sha256:#{Digest::SHA256.hexdigest(feed(ASTM_LISTING))}",
      )
      expect(concluded.sources.map(&:at)).to eq([ASTM_EARLIER, ASTM_AT])
    end

    it "adds nothing to a unit the listing states as the previous one did" do
      unchanged = unit_of(snapshot, "F42")
      expect(unchanged.events).to be_empty
      expect(statuses_of(unchanged)).to eq(["active"])
    end

    it "concludes a unit once, across the listings that keep missing it" do
      again = parse(at: "2026-12-10T00:00:00Z", previous: snapshot)
      concluded = unit_of(again, "E18")
      expect(concluded.events.map(&:type)).to eq(["conclusion"])
      expect(statuses_of(concluded)).to eq(%w[active concluded])
    end
  end

  describe "the register it writes" do
    it "writes one YAML file per unit, named by the designation ASTM gives " \
       "it, that reads back as the record" do
      Dir.mktmpdir do |dir|
        paths = described_class.write(units, dir)
        expect(paths.map { |path| File.basename(path) }).to eq(
          %w[a01.yaml e35.yaml f42.yaml j01.yaml f42.01.yaml f42.05.yaml
             f42.05.01.yaml f42.07.yaml f42.07.01.yaml f42.90.yaml
             f42.95.yaml],
        )
        read = Relaton::Org::Unit.from_yaml(File.read(paths[2]))
        expect(read.to_yaml).to eq(committee.to_yaml)
      end
    end
  end
end
