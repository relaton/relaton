require "digest"
require "json"
require "tmpdir"

# The pages of the ECSS site on 2026-12-09, read as the site serves them: the
# composition page, the members page, the two boards' pages, the TAAR list
# and the news of the I-Branch. The composition names the Steering Board and
# the Technical Authority and states four rows the register holds no unit
# for; the boards' pages state their seats as the rows of people that hold
# them, which the record carries for none of the people; the TAAR list states
# 31 disciplines; the news enumerates the branches, four existing and one
# new. The pages state the working groups only as several, and state no
# working group by its own name.
#
# The previous snapshot is three of the units as an earlier reading held
# them, one of which the later reading does not state.
ECSS_ORGANIZATION = "fixtures/ecss-organization.html".freeze
ECSS_MEMBERS = "fixtures/ecss-members.html".freeze
ECSS_STEERING_BOARD = "fixtures/ecss-steering-board.html".freeze
ECSS_TECHNICAL_AUTHORITY = "fixtures/ecss-technical-authority.html".freeze
ECSS_TAAR_DIFP = "fixtures/ecss-taar-difp.html".freeze
ECSS_BRANCHES = "fixtures/ecss-branches.html".freeze
ECSS_FETCHED_AT = "2026-12-09T00:00:00Z".freeze

# The people the pages name: the officers, the representatives, the area
# responsibles and the focal points of the boards. The records the parser
# writes carry none of them.
ECSS_PEOPLE = %w[
  PILZ NIKULAINEN CHIUSANO DOTZAUER CARPENTIERO MALLET PHILIPP-MAY
  BERNAERTS MEIJVOGEL FORSYSTHE TRILLAT HELLEY DUNCAN MANLEY OLSEN QIAN
  CASTANET BRAYFORD MUSIOLIK WILLIS LEGRAND VITOBELLO AMPATZIS EHRLICH
  WAGNER RINALDI AUVRAY FINDLAY APPRIOU REGNIER HIVERNIAU GERHARD LACROIX
  DIETRICH DESMAZEAUX VOTTA BLASONE MARTUCCI SCOPA ZACAGNINO MARIE DAVEY
  DESTEFANIS LACOMBA ISSLER FFENBERGER PAVONE NASIOUDIS TOULOUSE FERNANDEZ
  PIN LAINE GAILLARD CHAMAYOU LOBASCIO CHARRONT PROCHAZKA ROVATTI
  MORGAN-OWEN GIROUART HUBERTH FISCHER ATLASIS ROELLY ALBERS BARBU GONZALEZ
  RIEGER GUERIN COSSON TORLOTING ROHR SINIBALDI
].freeze

describe Relaton::Org::Parsers::Ecss do
  def contents_of(overrides = {})
    {
      "organization" => ECSS_ORGANIZATION,
      "members" => ECSS_MEMBERS,
      "steering-board" => ECSS_STEERING_BOARD,
      "technical-authority" => ECSS_TECHNICAL_AUTHORITY,
      "ta-area-responsibles" => ECSS_TAAR_DIFP,
      "branches" => ECSS_BRANCHES,
    }.to_h do |key, path|
      [key, overrides.key?(key) ? overrides[key] : feed(path)]
    end
  end

  def parse(contents = contents_of, at: ECSS_FETCHED_AT, previous: [])
    described_class.parse(contents, at: at, previous: previous)
  end

  def digest_of(path)
    Digest::SHA256.hexdigest(feed(path))
  end

  def unit_of(units, key)
    units.find { |unit| unit.id.end_with?("/#{key}") }
  end

  def keys_of(units)
    units.map { |unit| unit.id.split("/").last }
  end

  def roles_of(unit)
    unit.members.group_by(&:role)
      .transform_values(&:length)
  end

  let(:units) { parse }
  let(:board) { unit_of(units, "steering-board") }
  let(:authority) { unit_of(units, "technical-authority") }
  let(:system) { unit_of(units, "e-10") }
  let(:branch) { unit_of(units, "branch-m") }
  let(:inew) { unit_of(units, "branch-i") }

  it "states one record per unit the pages enumerate" do
    expect(units.length).to eq(38)
    expect(units.map(&:id).uniq.length).to eq(38)
    expect(keys_of(units)).to eq(
      %w[steering-board technical-authority] +
      %w[e-10 e-20 e-31 e-32 e-33-mech e-33-pyro e-34 e-35 e-40 e-50-comms
         e-50-ground-board e-60 e-70-gs e-70-ops e-80 i-branch general
         m-10 m-40 m-60 m-80 q-10 q-20 q-30 q-40 q-60 q-70 q-80 u-10 u-20
         u-30] +
      %w[branch-m branch-q branch-e branch-u branch-i],
    )
  end

  it "gives each unit the register URI of the key the reading gives it" do
    expect(board.id).to eq("https://relaton.org/units/ecss/steering-board")
    expect(system.id).to eq("https://relaton.org/units/ecss/e-10")
    expect(inew.id).to eq("https://relaton.org/units/ecss/branch-i")
  end

  it "reads the kind of a unit from the word the page states it by, " \
     "through the kinds scheme" do
    expect([board.kind.concept, board.kind.shared, board.kind.duration])
      .to eq(["Steering Board", "steering-board", "standing"])
    expect([authority.kind.concept, authority.kind.shared,
            authority.kind.duration])
      .to eq(["Technical Authority", "technical-authority", "standing"])
    expect(units.select { |unit| unit.kind.concept == "Discipline" }.length)
      .to eq(31)
    disciplines = units.select { |unit| unit.kind.shared == "technical-area" }
      .map(&:kind)
      .uniq do |kind|
      [kind.concept, kind.shared,
       kind.duration]
    end
    expect(disciplines).to contain_exactly(
      have_attributes(scheme: "ecss", concept: "Discipline",
                      shared: "technical-area", duration: "standing"),
    )
    expect(units.select { |unit| unit.kind.concept == "Branch" }.length)
      .to eq(5)
    expect([branch.kind.concept, branch.kind.shared, branch.kind.duration])
      .to eq(["Branch", "branch", "standing"])
    expect(units.map { |unit| unit.kind.scheme }).to all(eq("ecss"))
  end

  it "keeps the identifier the register URI is minted from as the canonical " \
     "one, with the abbreviation the board's page states" do
    expect(board.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq(
      [["ecss-slug", "steering-board", true],
       ["ecss-abbr", "SB", nil]],
    )
    expect(authority.identifiers.map(&:notation))
      .to eq(%w[technical-authority TA])
    expect(system.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq([["ecss-discipline", "E-10", true]])
    expect(unit_of(units, "e-50-ground-board").identifiers.first.notation)
      .to eq("E-50-Ground/Board")
    expect(unit_of(units, "general").identifiers.first.notation)
      .to eq("General")
    expect(inew.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq([["ecss-branch", "I", true]])
  end

  it "names a unit as the site names it, and no name twice" do
    expect(board.names.map(&:text)).to eq(["ECSS Steering Board"])
    expect(authority.names.map(&:text)).to eq(["ECSS Technical Authority"])
    expect(system.names.map { |name| [name.language, name.text] })
      .to eq([["en", "System engineering"]])
    expect(unit_of(units, "e-50-comms").names.map(&:text))
      .to eq(["Communications"])
    expect(unit_of(units, "e-70-ops").names.map(&:text)).to eq(["GSO"])
    expect(unit_of(units, "general").names.map(&:text))
      .to eq(["S, D and P documents"])
    expect(branch.names.map(&:text)).to eq(["Management"])
    expect(unit_of(units, "branch-q").names.map(&:text))
      .to eq(["Quality and Product Assurance"])
    expect(inew.names.map(&:text))
      .to eq(["Industrialization, production and maintenance"])
    # the TAAR list spells the discipline the news calls the I-Branch by
    # its own way: both are carried, each as its page states it
    expect(unit_of(units, "i-branch").names.map(&:text))
      .to eq(["Industrialization, Production and Maintenance"])
  end

  it "states the status the composition states, dated by the page that " \
     "states it" do
    expect(board.status.length).to eq(1)
    assignment = board.status.first
    expect([assignment.status, assignment.certainty, assignment.valid.from])
      .to eq(["active", "stated", "2025-10-14"])
    expect(assignment.source.feed).to eq("ecss-steering-board")
    expect(authority.status.first.valid.from).to eq("2026-11-25")
    expect(system.status.first.valid.from).to eq("2026-06")
    expect(system.status.first.source.feed).to eq("ecss-taar-difp")
    expect(branch.status.first.valid.from).to eq("2025-03-20")
    expect(branch.status.first.source.feed).to eq("ecss-branches")
    expect(units.map do |unit|
      unit.status.map(&:status)
    end).to all(eq(%w[active]))
  end

  it "states the parents the site states: the body over the boards and the " \
     "branches, and the Technical Authority over its disciplines" do
    expect(board.parents.length).to eq(1)
    parent = board.parents.first
    expect(parent.organization.ref).to eq("https://relaton.org/orgs/ecss")
    expect(parent.organization.name)
      .to eq("European Cooperation for Space Standardization")
    expect(parent.organization.abbreviation).to eq("ECSS")
    expect(parent.source.feed).to eq("ecss-organization")
    expect(branch.parents.first.organization.ref)
      .to eq("https://relaton.org/orgs/ecss")
    expect(branch.parents.first.source.feed).to eq("ecss-branches")
    expect(system.parents.length).to eq(1)
    expect(system.parents.first.unit.ref)
      .to eq("https://relaton.org/units/ecss/technical-authority")
    expect(system.parents.first.source.feed).to eq("ecss-taar-difp")
    expect(units.select { |unit| unit.parents.first.organization }.length)
      .to eq(7)
    expect(units.select { |unit| unit.parents.first.unit }.length).to eq(31)
  end

  it "records the organizations the boards seat, over the role the page " \
     "seats them with, and no seat twice" do
    expect(roles_of(board))
      .to eq("voting-member" => 7, "member" => 2, "observer" => 3)
    expect(roles_of(authority))
      .to eq("voting-member" => 7, "member" => 2)
    expect(board.members.filter_map { |member| member.member.abbreviation })
      .to eq(%w[ASI CNES DLR ESA NSO NSC CSA])
    expect(board.members.find { |member| member.member.name == "Eurospace" }
                 .role).to eq("voting-member")
    # four companies seat the industry's representatives for Eurospace, and
    # the record carries Eurospace once
    expect(board.members.count { |member| member.member.name == "Eurospace" })
      .to eq(1)
    expect(board.members.find do |member|
      member.member.name == "European Commission, DG DEFIS"
    end.role).to eq("observer")
    expect(board.members.map { |member| member.source.feed })
      .to all(eq("ecss-steering-board"))
    expect(authority.members.map { |member| member.source.feed })
      .to all(eq("ecss-technical-authority"))
  end

  it "mints the member organizations under the body's own register" do
    expect(board.members.map { |member| member.member.ref }).to eq(
      %w[https://relaton.org/orgs/ecss/members/asi
         https://relaton.org/orgs/ecss/members/cnes
         https://relaton.org/orgs/ecss/members/dlr
         https://relaton.org/orgs/ecss/members/esa
         https://relaton.org/orgs/ecss/members/nso
         https://relaton.org/orgs/ecss/members/uk-space-agency
         https://relaton.org/orgs/ecss/members/eurospace
         https://relaton.org/orgs/ecss/members/nsc
         https://relaton.org/orgs/ecss/members/csa
         https://relaton.org/orgs/ecss/members/eumetsat
         https://relaton.org/orgs/ecss/members/cen-cenelec
         https://relaton.org/orgs/ecss/members/european-commission-dg-defis],
    )
  end

  it "carries none of the people the pages name, in any record or in the " \
     "rows the reading sets aside" do
    units.each do |unit|
      ECSS_PEOPLE.each do |person|
        expect(unit.to_yaml).not_to include(person)
      end
    end
    reading = described_class::Snapshot.new(contents_of, at: ECSS_FETCHED_AT)
    set_aside = JSON.generate(reading.set_aside)
    ECSS_PEOPLE.each { |person| expect(set_aside).not_to include(person) }
  end

  it "states the formation the news of the I-Branch announces, decided by " \
     "the body the news states decided it" do
    event = inew.events.first
    expect([event.type, event.date, event.certainty, event.date_certainty])
      .to eq(["formation", "2025-03-20", "stated", "stated"])
    expect(event.decided_by.ref).to eq("https://relaton.org/orgs/ecss")
    expect(event.source.feed).to eq("ecss-branches")
    expect(units.reject { |unit| unit.id.end_with?("/branch-i") }
                .map(&:events)).to all(be_empty)
  end

  it "reads every fact of a record from the page it was stated on, named " \
     "with the digest of what the page held" do
    expect(board.sources.map do |source|
      [source.feed, source.at, source.sha256]
    end).to eq(
      [["ecss-organization", ECSS_FETCHED_AT, digest_of(ECSS_ORGANIZATION)],
       ["ecss-steering-board", ECSS_FETCHED_AT,
        digest_of(ECSS_STEERING_BOARD)]],
    )
    expect(board.sources.map(&:page)).to eq(
      ["https://ecss.nl/organization/",
       "https://ecss.nl/organization/steering-board/"],
    )
    expect(system.sources.map(&:feed)).to eq(%w[ecss-taar-difp])
    expect(system.sources.first.page)
      .to eq("https://ecss.nl/organization/ta-area-responsibles/")
    expect(inew.sources.map(&:feed)).to eq(%w[ecss-branches])
    expect(inew.sources.first.page)
      .to eq("https://ecss.nl/news/i-branch-is-born/")
  end

  it "reports nothing on any record, because the schemes hold all the " \
     "pages state" do
    expect(units.flat_map(&:diagnostics)).to be_empty
  end

  it "sets aside the rows the pages state that are no units, named with " \
     "the class the exclusions scheme gives each" do
    reading = described_class::Snapshot.new(contents_of, at: ECSS_FETCHED_AT)
    set_aside = reading.set_aside
    expect(set_aside.sum { |row| row["count"] }).to eq(141)
    composition = set_aside.select { |row| row["page"] == "ecss-organization" }
    expect(composition.map do |row|
      [row["class"], row["term"], row["count"]]
    end).to contain_exactly(
      ["posts-and-officers",
       "TA Area responsibles (TAAR) and Discipline Focal Points (DiFP)", 1],
      ["placeholders", "several Working Groups", 1],
      ["posts-and-officers",
       "ECSS Focal points for each ISO TC20/SC14 WG", 1],
    )
    board_pages = %w[ecss-steering-board ecss-technical-authority
                     ecss-taar-difp]
    boards = set_aside.select { |row| board_pages.include?(row["page"]) }
    expect(boards.map do |row|
      [row["page"], row["class"], row["count"]]
    end).to contain_exactly(
      ["ecss-steering-board", "posts-and-officers", 10],
      ["ecss-technical-authority", "posts-and-officers", 21],
      ["ecss-taar-difp", "posts-and-officers", 93],
    )
    members = set_aside.select { |row| row["page"] == "ecss-members" }
    expect(members.sum { |row| row["count"] }).to eq(13)
    expect(members.map { |row| row["class"] }).to all(eq("memberships"))
    expect(members.flat_map { |row| row["terms"] }).to include(
      "Norwegian Space Agency (NOSA)", "European Defense Agency (EDA)"
    )
    expect(set_aside.find { |row| row["page"] == "ecss-branches" })
      .to include("class" => "placeholders", "count" => 1)
  end

  it "writes the records of a snapshot as one YAML file per unit" do
    Dir.mktmpdir do |dir|
      written = described_class.write(units, dir)
      expect(written.length).to eq(38)
      expect(File.basename(written.first)).to eq("steering-board.yaml")
      reread = File.read(written.first, encoding: "UTF-8")
      expect(Relaton::Org::Unit.from_yaml(reread).id).to eq(board.id)
    end
  end

  it "carries a unit the register already held as it stands, where the " \
     "reading states it as it did" do
    again = parse(previous: units)
    expect(again.map(&:id)).to match_array(units.map(&:id))
    carried = unit_of(again, "steering-board")
    expect(carried.status.length).to eq(1)
    expect(carried.events).to be_empty
    expect(unit_of(again, "e-10").status.length).to eq(1)
    expect(unit_of(again, "branch-i").events.length).to eq(1)
  end

  it "concludes a unit the reading no longer states, dated by the reading " \
     "that missed it" do
    reduced = contents_of("ta-area-responsibles" => "")
    concluded = parse(reduced, previous: units)
    expect(concluded.length).to eq(38)
    dropped = concluded.select do |unit|
      unit.status.last.status == "concluded"
    end
    expect(dropped.length).to eq(31)
    expect(keys_of(dropped)).to all(
      be_nil.or(match(/e-|m-|q-|u-|i-branch|general/)),
    )
    expect(keys_of(concluded) - keys_of(dropped)).to match_array(
      %w[steering-board technical-authority branch-m branch-q branch-e
         branch-u branch-i],
    )
    first = unit_of(dropped, "e-10")
    in_force = first.status.last
    expect([in_force.status, in_force.certainty, in_force.valid.from])
      .to eq(["concluded", "inferred", ECSS_FETCHED_AT])
    expect(first.status[-2].valid.to).to eq(ECSS_FETCHED_AT)
    event = first.events.last
    expect([event.type, event.certainty, event.date_certainty])
      .to eq(["conclusion", "inferred", "inferred"])
    expect(event.date).to eq(ECSS_FETCHED_AT)
  end
end
