require "digest"
require "json"
require "tmpdir"

# The pages the IEEE SA site and the site of the 802 committee publish, read
# on 2026-12-09: the page of the IEEE SA Standards Board states the Board, the
# body it states the Board was established and appointed by, the standing
# committees of the Board its links state and the rosters of the Board; the
# page of each standing committee states the committee and the Board its
# breadcrumb states it under and the roster of the committee; the Groups page
# of the Industry Connections states the activities it holds as current and
# the ones it states as closed; and the site of the 802 committee states the
# committee, the groups its listing states under it, and the officers and the
# listings the reading carries none of. The pages were read with the scripts
# the site streams beside them and, on the page of the Board, the runs of the
# representatives table it repeats per country, trimmed.
#
# The previous snapshot is the register as an earlier reading held it, one
# reading of which the later reading does not state.
SASB = "fixtures/ieee-sasb.html".freeze
SASB_NESCOM = "fixtures/ieee-sasb-nescom.html".freeze
SASB_REVCOM = "fixtures/ieee-sasb-revcom.html".freeze
SASB_AUDCOM = "fixtures/ieee-sasb-audcom.html".freeze
SASB_PATCOM = "fixtures/ieee-sasb-patcom.html".freeze
SASB_PROCOM = "fixtures/ieee-sasb-procom.html".freeze
IC_GROUPS = "fixtures/ieee-ic-groups.html".freeze
LMSC = "fixtures/ieee-802.html".freeze
IEEE_FETCHED_AT = "2026-12-09T00:00:00Z".freeze

IEEE_SASB_URL = "https://standards.ieee.org/about/sasb/".freeze
IEEE_COMMITTEE_URLS = {
  nescom: "https://standards.ieee.org/about/sasb/nescom/",
  revcom: "https://standards.ieee.org/about/sasb/revcom/",
  audcom: "https://standards.ieee.org/about/sasb/audcom/",
  patcom: "https://standards.ieee.org/about/sasb/patcom/",
  procom: "https://standards.ieee.org/about/sasb/procom/",
}.freeze
IEEE_IC_URL =
  "https://standards.ieee.org/industry-connections/groups/".freeze
IEEE_LMSC_URL = "https://www.ieee802.org/".freeze

# The people the pages name: the officers and the members of the Board and of
# its committees, the representatives of the program, the chair and the staff
# leads of the 802 committee. The records the parser writes carry none of
# them.
IEEE_PEOPLE = %w[
  Wang Rosdahl Hiertz August Belmont Edwards Waters El-Sherif Mano Reilly
  Hagar Kochuparambil Haasz Bahn Gilb McDonald Annette Deborah Ramy
].freeze

describe Relaton::Org::Parsers::Ieee do
  def pages_of(overrides = {})
    {
      IEEE_SASB_URL => SASB,
      IEEE_COMMITTEE_URLS.fetch(:nescom) => SASB_NESCOM,
      IEEE_COMMITTEE_URLS.fetch(:revcom) => SASB_REVCOM,
      IEEE_COMMITTEE_URLS.fetch(:audcom) => SASB_AUDCOM,
      IEEE_COMMITTEE_URLS.fetch(:patcom) => SASB_PATCOM,
      IEEE_COMMITTEE_URLS.fetch(:procom) => SASB_PROCOM,
      IEEE_IC_URL => IC_GROUPS,
      IEEE_LMSC_URL => LMSC,
    }.map do |url, path|
      described_class::Page.new(url: url,
                                content: if overrides.key?(url)
                                           overrides[url]
                                         else
                                           feed(path)
                                         end)
    end
  end

  def parse(pages = pages_of, at: IEEE_FETCHED_AT, previous: [])
    described_class.parse(pages, at: at, previous: previous)
  end

  def digest_of(path)
    Digest::SHA256.hexdigest(feed(path))
  end

  def unit_of(units, slug)
    units.find { |unit| unit.id.end_with?("/#{slug}") }
  end

  def slugs_of(units)
    units.map { |unit| unit.id.rpartition("/").last }
  end

  def parents_of(unit)
    unit.parents.map { |parent| parent.unit&.ref || parent.organization&.name }
  end

  let(:units) { parse }
  let(:board) { unit_of(units, "sasb") }
  let(:nescom) { unit_of(units, "nescom") }
  let(:activity) { unit_of(units, "3d-body-processing") }
  let(:lmsc) { unit_of(units, "lmsc") }
  let(:group) { unit_of(units, "802.11") }
  let(:tag) { unit_of(units, "802.18") }

  it "states one record per unit the pages enumerate" do
    expect(units.length).to eq(90)
    expect(units.map(&:id).uniq.length).to eq(90)
    expect(slugs_of(units).first(6)).to eq(
      %w[sasb audcom nescom revcom patcom procom],
    )
    expect(units.count do |unit|
      unit.kind.shared == "industry-connections-activity"
    end).to eq(76)
    expect(slugs_of(units).last(8)).to eq(
      %w[lmsc 802.1 802.3 802.11 802.15 802.18 802.19 802.24],
    )
  end

  it "gives each unit the register URI of the slug the reading minted it " \
     "from" do
    expect(board.id).to eq("https://relaton.org/units/ieee/sasb")
    expect(nescom.id).to eq("https://relaton.org/units/ieee/nescom")
    expect(activity.id)
      .to eq("https://relaton.org/units/ieee/3d-body-processing")
    expect(group.id).to eq("https://relaton.org/units/ieee/802.11")
  end

  it "reads the kind of a unit from the word the site states it by, through " \
     "the kinds scheme" do
    expect([board.kind.scheme, board.kind.concept, board.kind.shared,
            board.kind.duration])
      .to eq(%w[ieee IEEE\ SA\ Standards\ Board standards-board standing])
    expect([nescom.kind.concept, nescom.kind.shared, nescom.kind.duration])
      .to eq(["Standing Committee", "standing-committee", "standing"])
    expect([activity.kind.concept, activity.kind.shared,
            activity.kind.duration])
      .to eq(["Industry Connections Activity", "industry-connections-activity",
              "standing"])
    expect([lmsc.kind.concept, lmsc.kind.shared, lmsc.kind.duration])
      .to eq(["LAN/MAN Standards Committee", "standards-committee", "standing"])
    expect([group.kind.concept, group.kind.shared, group.kind.duration])
      .to eq(["Working Group", "working-group", "time-bound"])
    expect([tag.kind.concept, tag.kind.shared, tag.kind.duration])
      .to eq(["Technical Advisory Group", "advisory-group", "standing"])
    expect(units.map { |unit| unit.kind.scheme }).to all(eq("ieee"))
  end

  it "keeps the short form the site states as the identifier the body gives " \
     "it, and the designation the listing states a group of the 802 " \
     "committee by" do
    expect(board.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation]
    end).to eq([["ieee-acronym", "SASB"]])
    expect(nescom.identifiers.map(&:notation)).to eq(%w[NesCom])
    expect(lmsc.identifiers.map(&:notation)).to eq(%w[LMSC])
    expect(group.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation]
    end).to eq([["ieee-project", "802.11"]])
    expect(tag.identifiers.map(&:notation)).to eq(%w[802.18])
    expect(units.count do |unit|
      unit.kind.shared == "industry-connections-activity" &&
        unit.identifiers.any? do |identifier|
          identifier.scheme == "ieee-acronym"
        end
    end).to eq(9)
    expect(activity.identifiers.map(&:notation)).to eq(%w[3DBP])
    expect(unit_of(units, "zero-trust-cybersecurity-for-health-technology-" \
                          "tools-services-and-devices").identifiers)
      .to be_empty
  end

  it "names a unit as the site names it, and no name twice" do
    expect(board.names.map(&:text)).to eq(["IEEE SA Standards Board"])
    expect(nescom.names.map(&:text)).to eq(["New Standards Committee"])
    expect(unit_of(units, "patcom").names.map(&:text))
      .to eq(["Patent Committee"])
    expect(lmsc.names.map(&:text))
      .to eq(["IEEE 802 LAN/MAN Standards Committee"])
    expect(group.names.map(&:text)).to eq(["Wireless LAN Working Group"])
    expect(tag.names.map(&:text)).to eq(["Radio Regulatory TAG"])
    expect(activity.names.map(&:text)).to eq(["3D Body Processing"])
    expect(units.count { |unit| unit.names.length == 1 }).to eq(90)
  end

  it "states the status the listing states, stated by the page that states " \
     "the unit" do
    expect(board.status.length).to eq(1)
    assignment = board.status.first
    expect([assignment.status, assignment.certainty])
      .to eq(%w[active stated])
    expect(assignment.source.feed).to eq("ieee-sasb")
    expect(nescom.status.first.source.feed).to eq("ieee-sasb")
    expect(activity.status.first.source.feed).to eq("ieee-ic-groups")
    expect(group.status.first.source.feed).to eq("ieee-802")
    expect(units.map { |unit| unit.status.map(&:status) })
      .to all(eq(%w[active]))
  end

  it "states the parents the pages state: the body the Board states it was " \
     "established and appointed by, the Board over its standing committees " \
     "and the 802 committee over its groups" do
    expect(board.parents.length).to eq(1)
    parent = board.parents.first
    expect([parent.organization.name, parent.organization.abbreviation])
      .to eq(["IEEE SA Board of Governors", "BOG"])
    expect(parent.source.feed).to eq("ieee-sasb")
    expect(parents_of(nescom)).to eq(["https://relaton.org/units/ieee/sasb"])
    expect(nescom.parents.first.source.feed).to eq("ieee-sasb-committee")
    expect(parents_of(group)).to eq(["https://relaton.org/units/ieee/lmsc"])
    expect(units.select do |unit|
      unit.kind.shared ==
                            "industry-connections-activity"
    end
                .map(&:parents)).to all(be_empty)
    expect(units.select { |unit| unit.parents.first&.organization }.length)
      .to eq(1)
    expect(units.select { |unit| unit.parents.first&.unit }.length).to eq(12)
    expect(lmsc.parents).to be_empty
  end

  it "dates nothing the pages date none of: no event is stated" do
    expect(units.map(&:events)).to all(be_empty)
  end

  it "carries none of the people the pages name, in any record or in the " \
     "rows the reading sets aside" do
    units.each do |unit|
      IEEE_PEOPLE.each do |person|
        expect(unit.to_yaml).not_to include(person)
      end
    end
    reading = described_class::Snapshot.new(pages_of, at: IEEE_FETCHED_AT)
    set_aside = JSON.generate(reading.set_aside)
    IEEE_PEOPLE.each { |person| expect(set_aside).not_to include(person) }
  end

  it "reads every fact of a record from the page it was stated on, named " \
     "with the digest of what the page held" do
    expect(board.sources.map do |source|
      [source.feed, source.at, source.sha256]
    end).to eq([["ieee-sasb", IEEE_FETCHED_AT, digest_of(SASB)]])
    expect(board.sources.map(&:page)).to eq([IEEE_SASB_URL])
    expect(nescom.sources.map do |source|
      [source.feed, source.page]
    end).to eq(
      [["ieee-sasb", IEEE_SASB_URL],
       ["ieee-sasb-committee", IEEE_COMMITTEE_URLS.fetch(:nescom)]],
    )
    expect(activity.sources.map(&:feed)).to eq(%w[ieee-ic-groups])
    expect(activity.sources.map(&:page)).to eq([IEEE_IC_URL])
    expect(group.sources.map(&:feed)).to eq(%w[ieee-802])
    expect(group.sources.map(&:page)).to eq([IEEE_LMSC_URL])
    expect(units.flat_map { |unit| unit.sources.map(&:at) })
      .to all(eq(IEEE_FETCHED_AT))
  end

  it "reports nothing on any record, because the schemes hold all the " \
     "pages state" do
    expect(units.flat_map(&:diagnostics)).to be_empty
  end

  it "sets aside the rows the pages state that no record carries, counted " \
     "for none of the people they name" do
    reading = described_class::Snapshot.new(pages_of, at: IEEE_FETCHED_AT)
    set_aside = reading.set_aside
    expect(set_aside.sum { |row| row["count"] }).to eq(71)
    board_rows = set_aside.select { |row| row["page"] == IEEE_SASB_URL }
    expect(board_rows.map do |row|
      [row["class"], row["count"]]
    end).to contain_exactly(
      ["posts-and-officers", 16],
      ["posts-and-officers", 3],
    )
    expect(board_rows.map { |row| row["note"] })
      .to all(include("carried for none of them"))
    committee_rows = set_aside.select do |row|
      row["page"].start_with?("#{IEEE_SASB_URL[0..-2]}/") &&
        row["page"] != IEEE_SASB_URL
    end
    expect(committee_rows.sum { |row| row["count"] }).to eq(41)
    expect(committee_rows.map { |row| row["class"] })
      .to all(eq("posts-and-officers"))
    expect(set_aside.find { |row| row["page"] == IEEE_IC_URL })
      .to include("class" => nil, "count" => 8,
                  "note" => "the closed activities the listing states, " \
                            "carried by no record of this reading")
    lmsc_rows = set_aside.select { |row| row["page"] == IEEE_LMSC_URL }
    expect(lmsc_rows.map do |row|
      [row["class"], row["count"]]
    end).to contain_exactly(
      ["posts-and-officers", 1], [nil, 1], [nil, 1]
    )
  end

  it "states the pages of the standing committees the page of the Board " \
     "states, in the order it states them" do
    sasb_page = pages_of.first
    expect(described_class.committee_pages_in(sasb_page)).to eq(
      [IEEE_COMMITTEE_URLS.fetch(:audcom),
       IEEE_COMMITTEE_URLS.fetch(:nescom),
       IEEE_COMMITTEE_URLS.fetch(:revcom),
       IEEE_COMMITTEE_URLS.fetch(:patcom),
       IEEE_COMMITTEE_URLS.fetch(:procom)],
    )
  end

  it "writes the records of a reading as one YAML file per unit" do
    Dir.mktmpdir do |dir|
      written = described_class.write(units, dir)
      expect(written.length).to eq(90)
      expect(File.basename(written.first)).to eq("sasb.yaml")
      reread = File.read(written.first, encoding: "UTF-8")
      expect(Relaton::Org::Unit.from_yaml(reread).id).to eq(board.id)
      expect(File.basename(written.last)).to eq("802.24.yaml")
    end
  end

  it "carries a unit the register already held as it stands, where the " \
     "reading states it as it did" do
    again = parse(previous: units)
    expect(again.map(&:id)).to match_array(units.map(&:id))
    carried = unit_of(again, "nescom")
    expect(carried.status.length).to eq(1)
    expect(carried.events).to be_empty
    expect(unit_of(again, "3d-body-processing").status.length).to eq(1)
  end

  it "concludes the units the reading no longer states, dated by the " \
     "reading that missed them" do
    reduced = pages_of(IEEE_LMSC_URL => "")
    concluded = parse(reduced, previous: units)
    expect(concluded.length).to eq(90)
    dropped = concluded.select do |unit|
      unit.status.last.status == "concluded"
    end
    expect(dropped.length).to eq(8)
    expect(slugs_of(dropped)).to all(
      eq("lmsc").or(match(/\A802\.\d+\z/)),
    )
    first = unit_of(dropped, "802.11")
    in_force = first.status.last
    expect([in_force.status, in_force.certainty, in_force.valid.from])
      .to eq(["concluded", "inferred", IEEE_FETCHED_AT])
    expect(first.status[-2].valid.to).to eq(IEEE_FETCHED_AT)
    event = first.events.last
    expect([event.type, event.certainty, event.date_certainty])
      .to eq(%w[conclusion inferred inferred])
    expect(event.date).to eq(IEEE_FETCHED_AT)
    expect(event.decision.identifier).to include("reading sha256:")
  end
end
