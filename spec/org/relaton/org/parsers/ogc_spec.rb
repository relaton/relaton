require "digest"
require "json"
require "tmpdir"

# The two registers of the OGC site on 2026-12-05
# (relaton/org-units-research ogc.md section 3), read through its WordPress REST
# API and cut to whole records that cover every shape they hold. A record of the
# Standards Working Groups (62 on that date, the post type
# standards-working-gr) states its title with the abbreviation in parentheses,
# its slug, the number the site gives the page, the terms of its area and the
# dates the page was published and modified; a record of the Domain Working
# Groups (35 on that date, the post type groups) states the same fields and no
# abbreviation. The two vocabularies are the site's own taxonomies, cut to the
# terms those records state. The site's list pages state 57 Standards Working
# Groups and 38 Domain Working Groups, and neither difference is explained.
#
# The registers state no state, no vote, no roster and no chair: the states are
# the words of the Technical Committee Policies and Procedures (05-020r27), and
# the votes and the rosters are stated in the documents the Technical Committee
# issues, which the site publishes as no register. So every record of the two
# registers carries the state the procedures give a subgroup that has not
# elected otherwise, with the certainty of an inference, and
# fixtures/ogc-swgs-stated.json holds what a reading states of three of the same
# records, under the one key a reading sets (Relaton::Org::Parsers::Ogc::Record):
# that form is the parser's own, and no fetched content holds it.
#
# The previous snapshot is three of the Standards Working Groups as an earlier
# reading held them, one of which the later snapshot does not state.
OGC_SWGS = "fixtures/ogc-swgs.json".freeze
OGC_SWGS_STATED = "fixtures/ogc-swgs-stated.json".freeze
OGC_SWGS_EARLIER = "fixtures/ogc-swgs-previous.json".freeze
OGC_SWG_AREAS = "fixtures/ogc-swg-areas.json".freeze
OGC_DWGS = "fixtures/ogc-dwgs.json".freeze
OGC_DWG_AREAS = "fixtures/ogc-dwg-areas.json".freeze
OGC_FETCHED_AT = "2026-12-05".freeze
OGC_FETCHED_EARLIER = "2026-11-05".freeze

describe Relaton::Org::Parsers::Ogc do
  def parse(swgs, dwgs = nil, at: OGC_FETCHED_AT, previous: [])
    described_class.parse(
      feed(swgs),
      dwgs ? feed(dwgs) : "[]",
      at: at,
      swg_areas: feed(OGC_SWG_AREAS),
      dwg_areas: feed(OGC_DWG_AREAS),
      previous: previous,
    )
  end

  def digest_of(path)
    Digest::SHA256.hexdigest(feed(path))
  end

  # One record of the Standards Working Groups as a reading states it
  def parse_one(row)
    parse_string(JSON.generate([row]))
  end

  def parse_string(content)
    described_class.parse(
      content, "[]",
      at: OGC_FETCHED_AT, swg_areas: feed(OGC_SWG_AREAS), dwg_areas: "[]"
    ).first
  end

  let(:units) { parse(OGC_SWGS, OGC_DWGS) }
  let(:geovolumes) { unit_of(units, "3d-geovolumes-swg-3dgeovol-swg") }
  let(:stated) { parse(OGC_SWGS_STATED) }

  it "states one record per page of the two registers" do
    expect(units.length).to eq(12)
    expect(units.map(&:id).uniq.length).to eq(12)
  end

  it "gives each unit the register URI of the slug the site gives its page" do
    expect(units.map(&:id).first).to eq(
      "https://relaton.org/units/ogc/3d-geovolumes-swg-3dgeovol-swg",
    )
    expect(unit_of(units, "university-domain-working-group").id).to eq(
      "https://relaton.org/units/ogc/university-domain-working-group",
    )
  end

  it "reads the kind of a unit from the register it is a page of, through " \
     "the kinds scheme" do
    groups = [["Standards Working Group", "standards-working-group",
               "standing"]]
    domains = [["Domain Working Group", "domain-working-group", "standing"]]
    expect(units.map do |unit|
      [unit.kind.concept, unit.kind.shared, unit.kind.duration]
    end).to eq((groups * 7) + (domains * 5))
    expect(geovolumes.kind.scheme).to eq("ogc")
  end

  it "reads the kind the record states where a reading states one, as the " \
     "scheme maps the committees of the body" do
    row = JSON.parse(feed(OGC_SWGS)).first
    row["ogc"] = { "kind" => "Technical Committee" }
    unit = parse_one(row)
    expect([unit.kind.concept, unit.kind.shared, unit.kind.duration])
      .to eq(["Technical Committee", "technical-committee", "standing"])
    expect(unit.parents.map { |parent| parent.organization&.ref })
      .to eq(["https://relaton.org/orgs/ogc"])
    expect(unit.diagnostics).to be_empty
  end

  it "keeps the slug as the canonical identifier, with the abbreviation the " \
     "title states and the number the site gives the page" do
    expect(geovolumes.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq(
      [["ogc-slug", "3d-geovolumes-swg-3dgeovol-swg", true],
       ["ogc-wg-abbrev", "3DGeoVol SWG", nil],
       ["ogc-rest-id", "19934", nil]],
    )
    expect(unit_of(units, "features-api-swg-featapi-swg").identifiers
      .map { |identifier| [identifier.scheme, identifier.notation] })
      .to eq([["ogc-slug", "features-api-swg-featapi-swg"],
              ["ogc-wg-abbrev", "FeatAPI SWG"], ["ogc-rest-id", "19925"]])
  end

  it "states no abbreviation a record does not: a Domain Working Group is " \
     "named without one" do
    expect(unit_of(units, "university-domain-working-group").identifiers
      .map(&:scheme)).to eq(%w[ogc-slug ogc-rest-id])
    expect(unit_of(units, "ogc-api-maps-swg-ogc-api-maps").identifiers[1]
      .notation).to eq("OGC API – Maps")
  end

  it "names a unit as the site names it, abbreviation included" do
    expect(geovolumes.names.map { |name| [name.language, name.text] })
      .to eq([["en", "3D GeoVolumes SWG (3DGeoVol SWG)"]])
  end

  it "states the state the procedures give a subgroup that has not elected " \
     "otherwise, with the certainty of an inference, dated by the snapshot" do
    assignment = geovolumes.status.first
    expect([assignment.status, assignment.valid.from, assignment.certainty])
      .to eq(["active", OGC_FETCHED_AT, "inferred"])
    expect(assignment.source.feed).to eq("ogc-rest-swg")
    expect(units.map { |unit| statuses_of(unit) }).to all(eq(["active"]))
  end

  it "maps the three states of the body through the status scheme" do
    scheme = Relaton::Org::Schemes
    expect(scheme.resolve(:status, "ogc", "persistent")).to eq("active")
    expect(scheme.resolve(:status, "ogc", "inactive")).to eq("dormant")
    expect(scheme.resolve(:status, "ogc", "disband")).to eq("concluded")
  end

  it "states the terms of the area of a record as its scope, in the order it " \
     "states them" do
    expect(geovolumes.scope.map { |scope| [scope.language, scope.text] })
      .to eq([["en", "3D"], ["en", "Geospatial"]])
    expect(unit_of(units, "cdb-swg-cdb-swg").scope).to be_empty
    expect(unit_of(units, "university-domain-working-group").scope.map(&:text))
      .to eq(["Academia", "Geospatial Data", "Location Innovation Academy"])
  end

  it "states the Technical Committee as an organization over every working " \
     "group, and holds no record of it" do
    expect(units.map do |unit|
      parent = unit.parents.first
      [parent.unit, parent.organization&.ref, parent.organization&.name,
       parent.organization&.abbreviation]
    end).to all(eq([nil, "https://relaton.org/orgs/ogc/tc",
                    "Technical Committee", "TC"]))
    expect(units.map { |unit| unit.parents.length }).to all(eq(1))
  end

  it "states the events and the members of a record only where a reading " \
     "states them" do
    expect(geovolumes.events).to be_empty
    expect(geovolumes.members).to be_empty
    expect(geovolumes.posts).to be_empty
  end

  it "reads the facts of every record from the register and the vocabulary " \
     "it was read through, named with the digest of what each held" do
    expect(geovolumes.sources.map do |source|
      [source.feed, source.at, source.sha256]
    end).to eq(
      [["ogc-rest-swg", OGC_FETCHED_AT, digest_of(OGC_SWGS)],
       ["ogc-rest-swg-area", OGC_FETCHED_AT, digest_of(OGC_SWG_AREAS)]],
    )
    expect(geovolumes.sources.map(&:page)).to eq(
      ["https://www.ogc.org/wp-json/wp/v2/standards-working-gr",
       "https://www.ogc.org/wp-json/wp/v2/standards-working-groups-tag"],
    )
    domain = unit_of(units, "university-domain-working-group")
    expect(domain.sources.map(&:feed)).to eq(%w[ogc-rest-dwg ogc-rest-dwg-area])
    expect(domain.sources.map(&:sha256))
      .to eq([digest_of(OGC_DWGS), digest_of(OGC_DWG_AREAS)])
  end

  it "reports nothing on any record, because the schemes hold all they state" do
    expect(units.flat_map(&:diagnostics)).to be_empty
  end

  it "carries a state no scheme knows and reports it, instead of dropping it" do
    row = JSON.parse(feed(OGC_SWGS)).first
    row["ogc"] = { "state" => "dissolved" }
    unit = parse_one(row)
    expect(unit.status.first.status).to eq("dissolved")
    expect(unit.status.first.certainty).to eq("stated")
    expect(unit.diagnostics.map(&:to_s)).to eq(
      ["#{unit.id} status[0]: \"dissolved\" is not a shared value of " \
       "status v2"],
    )
  end

  describe "a record a reading states the state, the vote and the roster of" do
    let(:citygml) { unit_of(stated, "citygml-swg-citygml-swg") }
    let(:cdb) { unit_of(stated, "cdb-swg-cdb-swg") }
    let(:featapi) { unit_of(stated, "features-api-swg-featapi-swg") }

    it "states a state in the words of the body as the status the scheme " \
       "maps it to, with the certainty of a statement" do
      expect(citygml.status.map do |assignment|
        [assignment.status, assignment.valid.from, assignment.certainty]
      end).to eq([["dormant", "2025-06-20", "stated"]])
      expect(cdb.status.map do |assignment|
        [assignment.status, assignment.valid.from, assignment.certainty]
      end).to eq([["concluded", "2025-09-24", "stated"]])
      expect(featapi.status.map(&:certainty)).to eq(["inferred"])
    end

    it "dates a stated state by the snapshot where the record dates it not" do
      row = JSON.parse(feed(OGC_SWGS)).first
      row["ogc"] = { "state" => "inactive" }
      unit = parse_one(row)
      expect([unit.status.first.status, unit.status.first.valid.from])
        .to eq(["dormant", OGC_FETCHED_AT])
    end

    it "states the annual vote on the continuation of a subgroup as an event " \
       "the Technical Committee decided, with the decision it gives" do
      vote = featapi.events.last
      expect([vote.type, vote.date, vote.certainty, vote.actor])
        .to eq(["continuation", "2025-09-24", "stated", nil])
      expect(vote.decided_by.to_yaml).to eq(
        "---\nref: https://relaton.org/orgs/ogc/tc\nname: Technical " \
        "Committee\nabbreviation: TC\n",
      )
      expect(vote.decision.to_yaml).to eq(
        "---\nidentifier: The Technical Committee voted to continue the " \
        "subgroup\n",
      )
    end

    it "states the body the procedures give each event to: the Planning " \
       "Committee approves a charter, the Technical Committee votes a " \
       "disbandment" do
      charter = featapi.events.first
      expect([charter.type, charter.date, charter.decided_by&.abbreviation])
        .to eq(["charter", "2019-06-12", "PC"])
      expect(charter.decision.ref)
        .to eq("https://www.ogc.org/standards/ogc-api-features/")
      disband = cdb.events.first
      expect([disband.type, disband.date, disband.decided_by&.abbreviation,
              disband.certainty])
        .to eq(["conclusion", "2025-09-24", "TC", "stated"])
      expect(disband.decision.identifier)
        .to eq("The Technical Committee voted to disband the subgroup")
      expect(cdb.events.length).to eq(1)
    end

    it "resolves the vote to continue a subgroup through the event types " \
       "scheme, so a record that states it reports nothing" do
      vote = JSON.parse(feed(OGC_SWGS_STATED)).find do |row|
        row["slug"] == "features-api-swg-featapi-swg"
      end["ogc"]["events"].last
      expect(vote["type"]).to eq("continuation vote")
      expect(Relaton::Org::Schemes.resolve(:event_types, "ogc", vote["type"]))
        .to eq("continuation")
      expect(stated.flat_map(&:diagnostics)).to be_empty
    end

    it "holds the roster as memberships of the role the procedures name, " \
       "over the term the reading dates them for" do
      expect(featapi.members.map do |membership|
        [membership.member.name, membership.role, membership.period,
         membership.valid&.from, membership.valid&.to]
      end).to eq(
        [
          ["A Member organization", "chair", "2024-2026", "2024-06-27", nil],
          ["Another Member organization", "voting-member", "2024-2026",
           "2024-06-27", "2025-09-23"],
          ["Another Member organization", "observer", "2024-2026",
           "2025-09-24", nil],
        ],
      )
      expect(featapi.posts).to be_empty
    end

    it "infers no role from the two missed votes the procedures name" do
      row = JSON.parse(feed(OGC_SWGS)).first
      row["ogc"] = {
        "members" => [{ "name" => "A Member organization",
                        "role" => "voting members" }],
      }
      unit = parse_one(row)
      expect(unit.members.map(&:role)).to eq(["voting-member"])
      expect(unit.members.first.valid).to be_nil
    end

    it "carries a role no scheme knows and reports it" do
      row = JSON.parse(feed(OGC_SWGS)).first
      row["ogc"] = {
        "members" => [{ "name" => "A Member organization", "role" => "TCC" }],
      }
      unit = parse_one(row)
      expect(unit.members.first.role).to eq("TCC")
      expect(unit.diagnostics.map(&:to_s)).to eq(
        ["#{unit.id} members[0]: \"TCC\" is not a shared value of " \
         "member_roles v#{Relaton::Org::Schemes.version(:member_roles)}"],
      )
    end
  end

  describe "a snapshot read against the previous one" do
    let(:previous) { parse(OGC_SWGS_EARLIER, at: OGC_FETCHED_EARLIER) }
    let(:snapshot) { parse(OGC_SWGS_STATED, previous: previous) }

    it "states one record for each unit of the two snapshots" do
      expect(snapshot.length).to eq(4)
      expect(previous.length).to eq(3)
    end

    it "keeps the status the register held, adds the one the reading states, " \
       "and states the event of the change the two state" do
      citygml = unit_of(snapshot, "citygml-swg-citygml-swg")
      event = citygml.events.last
      expect(citygml.status.map do |assignment|
        [assignment.status, assignment.valid.from, assignment.certainty]
      end).to eq([["active", OGC_FETCHED_EARLIER, "inferred"],
                  ["dormant", "2025-06-20", "stated"]])
      expect([event.type, event.date, event.certainty])
        .to eq(["dormancy", "2025-06-20", "stated"])
      expect(event.decision.identifier).to eq(
        "previous sha256:#{digest_of(OGC_SWGS_EARLIER)}; " \
        "current sha256:#{digest_of(OGC_SWGS_STATED)}",
      )
      expect(event.decision.ref).to eq(described_class::REGISTERS
        .fetch("standards-working-gr")[:page])
    end

    it "adds no event of a change the record states itself" do
      cdb = unit_of(snapshot, "cdb-swg-cdb-swg")
      expect(statuses_of(cdb)).to eq(%w[active concluded])
      expect(cdb.events.map { |event| [event.type, event.certainty] })
        .to eq([["conclusion", "stated"]])
      expect(cdb.events.first.decision.identifier)
        .to eq("The Technical Committee voted to disband the subgroup")
    end

    it "concludes a unit the snapshot no longer states, with the certainty " \
       "of the inference" do
      concluded = unit_of(snapshot, "sensorthings-swg-sensorthings")
      event = concluded.events.last
      expect([event.type, event.date, event.certainty])
        .to eq(["conclusion", OGC_FETCHED_AT, "inferred"])
      expect(statuses_of(concluded)).to eq(%w[active concluded])
      expect(concluded.status.last.valid.from).to eq(OGC_FETCHED_AT)
      expect(concluded.sources.map { |source| [source.feed, source.at] })
        .to eq([["ogc-rest-swg", OGC_FETCHED_EARLIER],
                ["ogc-rest-swg-area", OGC_FETCHED_EARLIER],
                ["ogc-rest-swg", OGC_FETCHED_AT]])
    end

    it "adds the event a reading states that the register did not hold" do
      featapi = unit_of(snapshot, "features-api-swg-featapi-swg")
      expect(featapi.events.map(&:type)).to eq(%w[charter continuation])
      expect(statuses_of(featapi)).to eq(["active"])
    end

    it "concludes a unit once, across the snapshots that keep missing it" do
      again = parse(OGC_SWGS_STATED, at: "2026-12-06", previous: snapshot)
      concluded = unit_of(again, "sensorthings-swg-sensorthings")
      expect(concluded.events.map(&:type)).to eq(%w[conclusion])
      expect(concluded.sources.map(&:at))
        .to eq([OGC_FETCHED_EARLIER, OGC_FETCHED_EARLIER, OGC_FETCHED_AT])
    end

    it "reports nothing on any record of the two snapshots" do
      expect(snapshot.flat_map(&:diagnostics)).to be_empty
    end
  end

  describe "the register it writes" do
    it "writes one YAML file per unit, named by the slug the site gives its " \
       "page, that reads back as the record" do
      Dir.mktmpdir do |dir|
        paths = described_class.write(units, dir)
        artificial = "the-artificial-intelligence-in-geoinformatics-" \
                     "domain-working-group.yaml"
        expect(paths.map { |path| File.basename(path) }).to eq(
          ["3d-geovolumes-swg-3dgeovol-swg.yaml",
           "agriculture-information-model-swg-aim-swg.yaml",
           "cdb-swg-cdb-swg.yaml", "citygml-swg-citygml-swg.yaml",
           "coverages-swg-coveragesswg.yaml",
           "features-api-swg-featapi-swg.yaml",
           "ogc-api-maps-swg-ogc-api-maps.yaml",
           "3d-information-management-domain-working-group.yaml",
           artificial,
           "data-quality-domain-working-group.yaml",
           "mobile-location-services-domain-working-group.yaml",
           "university-domain-working-group.yaml"],
        )
        read = Relaton::Org::Unit.from_yaml(File.read(paths.first))
        expect(read.to_yaml).to eq(geovolumes.to_yaml)
      end
    end
  end
end
