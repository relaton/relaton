require "digest"
require "tmpdir"

# The pages the UN and UNECE publish, read on 2026-12-09: the UN's main bodies
# page states the six principal organs and the Charter they were established
# under and the year the Organization was founded in; the five category pages
# state the subsidiary organs of the General Assembly with the resolutions
# that established them, a change of designation the Assembly decided, a
# transformation it decided, an appointment it makes at the beginning of each
# session, and the note that states the tribunal two of them replaced; the
# UNECE governing bodies page states the Commission and its Executive
# Committee, its sectoral committees and the bodies under them, the bodies it
# states under its category of other bodies, and the offices it fills — which
# no record carries; the ITC terms-of-reference page states the Committee, its
# bureau and its working parties with their symbols, the groups of experts the
# symbols state under the working parties, and the subsidiary bodies the World
# Forum and the Working Party on Dangerous Goods include; and the Centre's
# pages state the Centre, its parentage, its Plenary and its Bureau, and the
# terms of reference it works under.
UN_AT = "2026-12-09".freeze
UN_EARLIER = "2026-11-09".freeze

UN_ORG = "https://www.un.org".freeze
UN_MAIN = "#{UN_ORG}/en/about-us/main-bodies".freeze
GA_BASE = "#{UN_ORG}/en/ga/about/subsidiary".freeze
UNECE = "https://unece.org".freeze

describe Relaton::Org::Parsers::Un do
  def parse(pages: pages_of(UN_AT), at: UN_AT, previous: [])
    described_class.parse(pages, at: at, previous: previous)
  end

  def pages_of(_at)
    {
      main_bodies: [page(UN_MAIN, "un-main-bodies.html")],
      ga_boards: [page("#{GA_BASE}/boards.shtml", "un-ga-boards.html")],
      ga_commissions: [page("#{GA_BASE}/commissions.shtml",
                            "un-ga-commissions.html")],
      ga_committees: [page("#{GA_BASE}/committees.shtml",
                           "un-ga-committees.html")],
      ga_councils: [page("#{GA_BASE}/councils.shtml", "un-ga-councils.html")],
      ga_other: [page("#{GA_BASE}/other.shtml", "un-ga-other.html")],
      unece_governing_bodies: [page("#{UNECE}/governing-bodies",
                                    "unece-governing-bodies.html")],
      unece_itc_terms_of_reference: [page(
        "#{UNECE}/transport/terms-reference",
        "unece-itc-terms-of-reference.html",
      )],
      unece_cefact_introduction: [page(
        "#{UNECE}/trade/uncefact/introduction",
        "unece-cefact-introduction.html",
      )],
      unece_cefact_bureau: [page("#{UNECE}/trade/uncefact/bureau",
                                 "unece-cefact-bureau.html")],
      unece_cefact_plenary: [page(
        "#{UNECE}/trade/cefact/uncefact-31st-plenary",
        "unece-cefact-plenary.html",
      )],
      unece_cefact_terms_of_reference: [page(
        "#{UNECE}/trade/uncefact/policiesprocedures-and-termsreference",
        "unece-cefact-terms-of-reference.html",
      )],
    }
  end

  # One page as a run fetched it, from the fixture that holds what it stated
  def page(url, file)
    described_class::Page.new(url: url, content: read_fixture(file))
  end

  def of(units, slug)
    units.find { |unit| unit.id == "https://relaton.org/units/un/#{slug}" }
  end

  def events_of(unit)
    unit.events.map(&:type)
  end

  let(:units) { parse }
  let(:ga) { of(units, "ga") }
  let(:wp29) { of(units, "ece-trans-wp-29") }
  let(:itc) { of(units, "inland-transport-committee") }
  let(:cefact) { of(units, "cefact") }

  it "states one record per organ and committee the pages state, in one " \
     "register" do
    expect(units.length).to eq(123)
    expect(units.map(&:id).uniq.length).to eq(123)
    expect(units.map(&:id)).to all(start_with("https://relaton.org/units/un/"))
    expect(units.map { |unit| unit.sdo.name }.uniq).to eq(["United Nations"])
  end

  it "states the six principal organs the main bodies page states" do
    expect(units.first(6).map(&:id)).to eq(
      %w[ga sc ecosoc tc icj secretariat].map do |slug|
        "https://relaton.org/units/un/#{slug}"
      end,
    )
  end

  it "mints a principal organ's register URI from the designation the UN " \
     "gives it, and the Secretariat's from its name" do
    expect(ga.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq([["un-body-code", "GA", true]])
    expect(of(units, "secretariat").identifiers).to be_empty
  end

  it "reads the kind of each principal organ through the kinds scheme, with " \
     "the duration the shared concept carries" do
    expect(units.first(6).map do |unit|
      [unit.kind.concept, unit.kind.shared, unit.kind.duration]
    end).to eq(
      [
        ["General Assembly", "general-assembly", "standing"],
        ["Council", "council", "standing"],
        ["Council", "council", "standing"],
        ["Council", "council", "standing"],
        ["Court", "court", "standing"],
        ["Secretariat", "secretariat", "standing"],
      ],
    )
  end

  it "reports no kind diagnostic on the principal organs, every word the " \
     "pages state mapping to a shared concept" do
    expect(units.first(6).select { |unit| unit.diagnostics.any? }).to eq([])
  end

  it "dates the establishment of a principal organ by the year the page " \
     "states the Organization was founded in, with the Charter the page " \
     "states they were established under" do
    event = ga.events.first
    expect([event.type, event.date, event.certainty, event.date_certainty])
      .to eq(["formation", "1945", "stated", "stated"])
    expect(event.decision.ref)
      .to eq("#{UN_ORG}/en/about-us/un-charter/chapter-3")
    expect(event.decision.identifier).to eq("UN Charter")
  end

  it "states the subsidiary organs the category pages list, each under the " \
     "Assembly and with the resolution that established it" do
    board = of(units, "board-of-auditors")
    expect(board.parents.map { |parent| parent.unit.ref }).to eq([ga.id])
    event = board.events.first
    expect([event.type, event.date, event.certainty]).to eq(
      ["formation", nil, "stated"],
    )
    expect(event.decision.identifier).to eq("GA resolution 74 (I)")
    expect(event.decision.ref).to eq("http://undocs.org/en/A/RES/74%28I%29")
  end

  it "reads the kind of a subsidiary organ from the words of its name, " \
     "through the kinds scheme" do
    expect(of(units, "trade-and-development-board").kind.shared)
      .to eq("board")
    expect(of(units, "advisory-board-on-disarmament-matters").kind.shared)
      .to eq("advisory-board")
    expect(of(units, "special-committee-on-peacekeeping-operations")
      .kind.shared).to eq("committee")
    expect(of(units, "united-nations-environment-assembly-of-the" \
               "-united-nations-environment-programme-unep")
      .kind.shared).to eq("general-assembly")
    expect(of(units, "council-of-the-united-nations-university").kind.shared)
      .to eq("council")
    expect(of(units, "joint-inspection-unit").kind.shared).to eq("office")
  end

  it "states the documents a bracket names whole as the page states them, " \
     "and dates none of them" do
    board = of(units, "executive-board-of-the-united-nations-children-s-fund")
    expect(board.events.length).to eq(1)
    expect(board.events.first.decision.identifier)
      .to eq("GA resolution 57 (I) and 48/162")
    expect(board.events.first.decision.ref)
      .to eq("http://undocs.org/en/A/RES/57%28I%29")
    expect(board.events.first.date).to be_nil
  end

  it "states the change of designation the Assembly decided on the organ it " \
     "changed" do
    unep = of(units,
              "united-nations-environment-assembly-of-the-united-nations-environment-programme-unep")
    expect(events_of(unep)).to eq(["renaming"])
    expect(unep.events.first.decision.identifier).to eq("A/RES/67/251")
  end

  it "states the transformation the Assembly decided on the organ the " \
     "Commission on Human Settlements became" do
    habitat = of(units,
                 "governing-council-of-the-united-nations-human-settlements-programme-un-habitat")
    expect(events_of(habitat)).to eq(["replacement"])
    expect(habitat.events.first.decision.identifier).to eq("resolution 56/206")
  end

  it "states the event an item's note names, dated by the date the note " \
     "states, with the tribunal it replaced" do
    tribunal = of(units, "united-nations-appeals-tribunal")
    expect(events_of(tribunal)).to eq(%w[formation replacement])
    replacement = tribunal.events.last
    expect(replacement.date).to eq("2009-12-31")
    expect(replacement.predecessors.map(&:notation))
      .to eq(["UN Administrative Tribunal"])
    expect(replacement.decision.identifier).to eq("61/261")
  end

  it "states no event for an organ the page appoints at the beginning of " \
     "each session, and none for one it states no resolution of" do
    expect(of(units, "credentials-committee").events).to be_empty
    expect(of(units, "general-committee").events).to be_empty
  end

  it "states a body the governing bodies page states a sectoral committee " \
     "over by the word the page states its kind by" do
    expect(itc.kind.concept).to eq("Sector committee")
    expect(itc.kind.shared).to eq("standards-committee")
    expect(itc.kind.duration).to eq("standing")
  end

  it "states the Commission the page names in one heading with its " \
     "Executive Committee, the one under the other" do
    expect(of(units, "ece").kind.concept).to eq("Regional Commission")
    expect(of(units, "ece").kind.shared).to eq("regional-commission")
    expect(of(units, "ece").parents).to be_empty
    excom = of(units, "executive-committee")
    expect(excom.parents.map { |parent| parent.unit.ref })
      .to eq([of(units, "ece").id])
    expect(excom.kind.shared).to eq("committee")
  end

  it "states the body a committee stands under where the page states the " \
     "committees it holds, and carries no officer the page names" do
    section = of(units, "ge-1")
    expect(section.names.first.text)
      .to eq("Specialized Section on Standardization of Fresh Fruit and " \
             "Vegetables (GE.1)")
    expect(section.parents.map { |parent| parent.unit.ref })
      .to eq([of(units,
                 "steering-committee-on-trade-capacity-and-standards").id])
    expect(section.posts).to be_empty
    expect(section.secretariats).to be_empty
    expect(of(units, "bureau-of-inland-transport-committee").posts)
      .to be_empty
  end

  it "states the Committee's subsidiary bodies its terms-of-reference page " \
     "states, each with the symbol the page gives it" do
    expect(wp29.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq([["un-symbol-organ", "ECE/TRANS/WP.29", true]])
    expect(wp29.kind.concept).to eq("Working Party")
    expect(wp29.parents.map { |parent| parent.unit.ref }).to eq([itc.id])
    expect(of(units, "bureau-of-inland-transport-committee").parents
      .map { |parent| parent.unit.ref }).to eq([itc.id])
  end

  it "states the World Forum by the kind its name states none of and its " \
     "symbol does" do
    expect(wp29.kind.shared).to eq("working-party")
  end

  it "states the working parties the World Forum and the Working Party on " \
     "Dangerous Goods include under the body that includes them" do
    expect(units.select do |unit|
      unit.parents.any? do |parent|
        parent.unit&.ref == wp29.id
      end
    end.map(&:id)).to eq(
      %w[grpe grsg grva gre grsp grb].map do |slug|
        "https://relaton.org/units/un/#{slug}"
      end,
    )
    ac1 = of(units, "ece-trans-wp-15-ac-1")
    expect(ac1.parents.map { |parent| parent.unit.ref })
      .to eq([of(units, "ece-trans-wp-15").id])
    expect(ac1.kind.concept).to eq("Joint Meeting")
  end

  it "states the groups of experts a working party or a subcommittee holds " \
     "under the body its symbol states, and the one the page states no " \
     "parent of under the Committee" do
    expect(of(units, "ece-trans-sc-2-geurl").parents.map do |parent|
      parent.unit.ref
    end).to eq([of(units, "ece-trans-sc-2").id])
    expect(of(units, "ece-trans-wp-5-ge-2").parents.map do |parent|
      parent.unit.ref
    end).to eq([of(units, "ece-trans-wp-5").id])
    expect(of(units, "aetr").parents.map { |parent| parent.unit.ref })
      .to eq([itc.id])
  end

  it "states the parentage of the Centre the words its introduction states " \
     "it by, and the terms of reference its page states it works under" do
    expect(cefact.parents.length).to eq(2)
    expect(cefact.parents.first.unit.ref).to eq(of(units, "ece").id)
    expect(cefact.parents.last.organization.name)
      .to eq("UNECE Committee on Trade")
    expect(cefact.parents.last.unit).to be_nil
    expect(cefact.charter.document.identifier)
      .to eq("ECE/TRADE/C/CEFACT/2017/15")
    expect(cefact.charter.document.ref)
      .to eq("#{UNECE}/trade/documents/session-documents/" \
             "consolidated-uncefact-mandate-and-terms-reference")
  end

  it "states the Centre's Plenary and Bureau under the Centre" do
    plenary = of(units, "un-cefact-plenary")
    expect(plenary.kind.concept).to eq("Plenary")
    expect(plenary.kind.shared).to eq("general-assembly")
    expect(plenary.parents.map { |parent| parent.unit.ref }).to eq([cefact.id])
    bureau = of(units, "un-cefact-bureau")
    expect(bureau.kind.concept).to eq("Bureau")
    expect(bureau.kind.shared).to eq("bureau")
    expect(bureau.parents.map { |parent| parent.unit.ref }).to eq([cefact.id])
  end

  it "states a body the pages list active, with the page it was read from" do
    assignment = itc.status.first
    expect(assignment.status).to eq("active")
    expect(assignment.certainty).to eq("stated")
    expect(assignment.source.feed).to eq("unece-governing-bodies")
    expect(assignment.source.page).to eq("#{UNECE}/governing-bodies")
  end

  it "names every page a body was read from, with the digest of what each " \
     "held" do
    expect(itc.sources.map(&:feed)).to eq(
      %w[unece-governing-bodies unece-itc-terms-of-reference],
    )
    expect(itc.sources.map(&:at).uniq).to eq([UN_AT])
    expect(itc.sources.map(&:sha256)).to eq(
      %w[unece-governing-bodies.html unece-itc-terms-of-reference.html]
        .map { |file| Digest::SHA256.hexdigest(read_fixture(file)) },
    )
    expect(wp29.sources.map(&:feed)).to eq(["unece-itc-terms-of-reference"])
    expect(ga.sources.map(&:feed)).to eq(["un-main-bodies"])
    expect(of(units, "board-of-auditors").sources.map(&:feed))
      .to eq(["un-ga-boards"])
  end

  it "reports no kind diagnostic on any record, every word the pages name " \
     "a body by mapping to a shared concept" do
    expect(units.select { |unit| unit.diagnostics.any? }).to eq([])
  end

  describe "a reading read against a previous one" do
    let(:earlier) { parse(pages: pages_of(UN_EARLIER), at: UN_EARLIER) }
    let(:snapshot) do
      pages = pages_of(UN_AT)
      pages[:ga_councils] = []
      parse(pages: pages, previous: earlier)
    end

    it "states one record for each organ of the two readings" do
      expect(snapshot.length).to eq(123)
    end

    it "concludes a body the reading no longer states, with the certainty " \
       "of the inference" do
      concluded = of(snapshot, "human-rights-council")
      event = concluded.events.last
      expect(event.type).to eq("conclusion")
      expect(event.date).to eq(UN_AT)
      expect(event.certainty).to eq("inferred")
      expect(event.date_certainty).to eq("inferred")
      expect(concluded.status.last.certainty).to eq("inferred")
      expect(concluded.status.last.valid.from).to eq(UN_AT)
      expect(concluded.status.first.valid.to).to eq(UN_AT)
      expect(concluded.sources.map(&:at).uniq)
        .to eq([UN_EARLIER, UN_AT])
    end

    it "adds nothing to a body the reading states as the previous one did" do
      unchanged = of(snapshot, "board-of-auditors")
      expect(unchanged.events.map(&:type)).to eq(["formation"])
      expect(unchanged.status.length).to eq(1)
    end

    it "carries the history the previous record held of a body the reading " \
       "states an event for" do
      tribunal = of(snapshot, "united-nations-appeals-tribunal")
      expect(events_of(tribunal)).to eq(%w[formation replacement])
      expect(tribunal.status.length).to eq(1)
    end
  end

  describe "the register it writes" do
    it "writes one YAML file per unit, named by the last part of its " \
       "register URI, that reads back as the record" do
      Dir.mktmpdir do |dir|
        paths = described_class.write(units, dir)
        expect(paths.length).to eq(123)
        expect(File.basename(paths.first)).to eq("ga.yaml")
        read = Relaton::Org::Unit.from_yaml(File.read(paths.first))
        expect(read.to_yaml).to eq(ga.to_yaml)
      end
    end
  end
end
