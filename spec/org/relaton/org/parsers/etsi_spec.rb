require "digest"
require "tmpdir"

# The registers of 2026-12-09, as the portal and the public listing state
# them. The selector states sixty-six bodies: a technical committee the public
# listing states a Technical Committee and a card of, a technical body the
# listing states no card of, an industry specification group the listing
# states a card of and one it states none for, an open-source group, the
# governance bodies the selector classes as governance, the two partnership
# projects, and the special entries two of which are not units at all. The
# closed register states seventy-eight rows: a technical committee closed with
# a date and no note, one whose note states a transfer the register links and
# the reading holds the successor of, one whose note names a successor the
# portal addresses by a number no record holds, one whose note states a
# transfer it links no address of, a group of a body the selector holds, a
# joint working group the register states three rows of, a body whose type
# the kinds scheme holds no shared value for, and a body the selector holds
# under its acronym still.
#
# The public listing states forty-nine group cards over its pages: the cards
# of forty-seven bodies the selector holds a row for, and two working groups
# neither register states a row for.
ETSI_LISTING = "fixtures/etsi-tb-selector.html".freeze
ETSI_CLOSED = "fixtures/etsi-closed-tbs.html".freeze
ETSI_GROUPS = (1..9).map do |n|
  "fixtures/etsi-technical-groups-#{n}.json"
end.freeze
ETSI_AT = "2026-12-09".freeze
ETSI_LATER = "2027-01-09".freeze

describe Relaton::Org::Parsers::Etsi do
  def parse(listing: ETSI_LISTING, at: ETSI_AT, previous: [])
    described_class.parse(
      feed(listing),
      closed: feed(ETSI_CLOSED),
      groups: ETSI_GROUPS.map { |name| feed(name) },
      at: at,
      previous: previous,
    )
  end

  def unit_of_key(units, key)
    units.find { |unit| unit.id == "https://relaton.org/units/etsi/#{key}" }
  end

  let(:units) { parse }
  let(:cyber) { unit_of_key(units, "824") }
  let(:smartm2m) { unit_of_key(units, "smartm2m") }

  it "states one record per row the registers state" do
    expect(units.length).to eq(142)
    expect(units.map(&:id).uniq.length).to eq(142)
  end

  it "gives a body of the selector the register URI of the number the " \
     "portal addresses it by, and a body of the closed register the register " \
     "URI of the designation its row states" do
    expect(cyber.id).to eq("https://relaton.org/units/etsi/824")
    expect(smartm2m.id).to eq("https://relaton.org/units/etsi/smartm2m")
    expect(unit_of_key(units, "sec-esi").id)
      .to eq("https://relaton.org/units/etsi/sec-esi")
  end

  it "mints a key of its own for the rows the closed register repeats" do
    expect(units.map(&:id).count { |id| id.include?("saftey") }).to eq(3)
    expect(unit_of_key(units, "saftey-jwg-tc106x-4")).not_to be_nil
    expect(unit_of_key(units, "saftey-jwg-tc106x-7")).not_to be_nil
    expect(unit_of_key(units, "saftey-jwg-tc108")).not_to be_nil
  end

  it "sets aside the entries that are not units and the cards whose body " \
     "the selector states no row for" do
    snapshot = described_class::Snapshot.new(
      feed(ETSI_LISTING), closed: feed(ETSI_CLOSED),
                          groups: ETSI_GROUPS.map do |name|
                            feed(name)
                          end, at: ETSI_AT
    )
    expect(snapshot.set_aside).to eq(
      ["Collective Letters", "Workshops, meetings, conferences",
       "Fifth Generation Fixed Network (F5G) Working Group",
       "MTS AI Working Group"],
    )
  end

  it "reads the kind of a body of the selector from the card the public " \
     "listing states for it" do
    expect(cyber.kind.concept).to eq("Technical Committee")
    expect(cyber.kind.shared).to eq("technical-committee")
    expect(cyber.kind.duration).to eq("standing")
    expect(unit_of_key(units, "789").kind.shared)
      .to eq("industry-specification-group")
    expect(unit_of_key(units, "845").kind.shared)
      .to eq("software-development-group")
  end

  it "states the source of a kind the public listing stated beside the " \
     "source the selector stated the rest from" do
    feeds = cyber.sources.map(&:feed)
    expect(feeds).to eq(%w[etsi-tb-selector etsi-technical-groups])
    expect(cyber.kind.source.feed).to eq("etsi-technical-groups")
    expect(cyber.status.first.source.feed).to eq("etsi-tb-selector")
  end

  it "reads the kind of a body the listing states no card for from the word " \
     "its class or its name states" do
    expect(unit_of_key(units, "160").kind.concept).to eq("TB")
    expect(unit_of_key(units, "160").kind.shared).to eq("technical-body")
    expect(unit_of_key(units, "78").kind.concept).to eq("General Assembly")
    expect(unit_of_key(units, "78").kind.shared).to eq("general-assembly")
    expect(unit_of_key(units, "369").kind.shared)
      .to eq("partnership-project")
    expect(unit_of_key(units, "854").kind.shared)
      .to eq("industry-specification-group")
  end

  it "carries the kind a row of the closed register states, where the kinds " \
     "scheme holds it, and carries it whole where it does not" do
    expect(smartm2m.kind.concept).to eq("TC")
    expect(smartm2m.kind.shared).to eq("technical-committee")
    expect(unit_of_key(units, "zsm-wg-noc").kind.concept).to eq("WG NOC")
    expect(unit_of_key(units, "ngn").kind.concept).to eq("SG")
  end

  it "reports the kinds no scheme holds a shared value for" do
    reporting = units.select { |unit| unit.diagnostics.any? }
    expect(reporting.length).to eq(15)
    expect(reporting).to include(unit_of_key(units, "684"))
    expect(reporting).to include(unit_of_key(units, "928"))
    expect(reporting).to all(satisfy do |unit|
      unit.diagnostics.first.to_s.include?("etsi has no shared value")
    end)
  end

  it "gives a body of the selector the number the portal addresses it by " \
     "and the acronym its link prints, and a body of the closed register the " \
     "acronym its row states" do
    expect(cyber.identifiers.map(&:scheme))
      .to eq(%w[etsi-tbid etsi-tb-acronym])
    expect(cyber.identifiers.map(&:canonical)).to eq([true, nil])
    expect(smartm2m.identifiers.map(&:notation)).to eq(%w[SmartM2M])
  end

  it "states no identifier of a group of a body, whose group names the " \
     "parent and not the group" do
    expect(unit_of_key(units, "zsm-wg-noc").identifiers).to be_empty
  end

  it "states the name the row states" do
    expect(cyber.names.map(&:text)).to eq(["Cyber Security"])
    expect(smartm2m.names.map(&:text))
      .to eq(["Smart Machine-to-Machine Communications"])
  end

  it "states a body of the selector active, as the listing does, and a body " \
     "of the closed register concluded from the date its row states" do
    expect(cyber.status.length).to eq(1)
    expect(cyber.status.first.status).to eq("active")
    expect(cyber.status.first.certainty).to eq("stated")
    expect(cyber.status.first.valid).to be_nil

    expect(smartm2m.status.first.status).to eq("concluded")
    expect(smartm2m.status.first.certainty).to eq("stated")
    expect(smartm2m.status.first.valid.from).to eq("2025-12-04")
  end

  it "states the body a row of the closed register names in its group as " \
     "the parent of the group it closes" do
    noc = unit_of_key(units, "zsm-wg-noc")
    expect(noc.parents.length).to eq(1)
    expect(noc.parents.first.unit.ref)
      .to eq("https://relaton.org/units/etsi/862")
    expect(noc.parents.first.unit.scheme).to eq("etsi-tb-acronym")
    expect(noc.parents.first.unit.notation).to eq("ZSM")

    wg2 = unit_of_key(units, "rrs-wg2")
    expect(wg2.parents.first.unit.ref)
      .to eq("https://relaton.org/units/etsi/713")
    expect(units.count { |unit| unit.parents.any? }).to eq(4)
  end

  it "states the closure a row of the closed register states, dated by the " \
     "date its row states and holding the note whole as the decision" do
    expect(smartm2m.events.length).to eq(1)
    event = smartm2m.events.first
    expect(event.type).to eq("conclusion")
    expect(event.date).to eq("2025-12-04")
    expect(event.certainty).to eq("stated")
    expect(event.date_certainty).to eq("stated")
    expect(event.decision.identifier)
      .to eq("TC SmartM2M deliverables will be maintained by TC DATA")
    expect(event.successors).to be_empty
  end

  it "states the closure of a body whose note states a transfer a " \
     "replacement, with the successor the note names" do
    qsc = unit_of_key(units, "qsc")
    expect(qsc.events.first.type).to eq("replacement")
    successor = qsc.events.first.successors.first
    expect(successor.scheme).to eq("etsi-tbid")
    expect(successor.notation).to eq("856")
    expect(successor.ref).to be_nil
  end

  it "names the register URI of a successor the reading holds" do
    plt = unit_of_key(units, "plt")
    successor = plt.events.first.successors.first
    expect(successor.ref).to eq("https://relaton.org/units/etsi/689")
    expect(successor.notation).to eq("689")

    sec_li = unit_of_key(units, "sec-li")
    expect(sec_li.events.first.successors.first.ref)
      .to eq("https://relaton.org/units/etsi/608")
  end

  it "states the closure of a body whose note states a transfer it links no " \
     "address of a conclusion, for no successor is the statement's own" do
    f5g = unit_of_key(units, "f5g")
    expect(f5g.events.first.type).to eq("conclusion")
    expect(f5g.events.first.successors).to be_empty
    expect(f5g.events.first.decision.identifier).to include(
      "transferred to TC ATTM WG F5G",
    )
  end

  it "states the body of the selector and the body of the closed register " \
     "that answer to one acronym as the two units their kinds make them" do
    closed = unit_of_key(units, "sai")
    active = unit_of_key(units, "913")
    expect(closed.kind.shared).to eq("industry-specification-group")
    expect(active.kind.shared).to eq("technical-committee")
    expect(closed.id).not_to eq(active.id)
  end

  it "carries the statuses and the events a record held once, and only once" do
    reparsed = parse(previous: units)
    carried = reparsed.find { |unit| unit.id == smartm2m.id }
    expect(carried.status.map(&:status)).to eq(%w[concluded])
    expect(carried.events.map(&:type)).to eq(%w[conclusion])
  end

  it "concludes a unit the register dropped from the pair of snapshots" do
    dropped = described_class.parse(
      feed(ETSI_LISTING).sub(
        %r{<td class="TB"><a title="Cyber Security".*?</td>}m, ""
      ),
      closed: feed(ETSI_CLOSED),
      groups: ETSI_GROUPS.map { |name| feed(name) },
      at: ETSI_LATER,
      previous: units,
    ).find { |unit| unit.id == cyber.id }
    expect(dropped.status.map(&:status))
      .to eq(%w[active concluded])
    expect(dropped.status.last.certainty).to eq("inferred")
    expect(dropped.status.last.valid.from).to eq(ETSI_LATER)
    expect(dropped.events.last.type).to eq("conclusion")
    expect(dropped.events.last.date).to eq(ETSI_LATER)
    expect(dropped.events.last.certainty).to eq("inferred")
  end
end
