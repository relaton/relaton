require "digest"
require "json"
require "tmpdir"

# The register of groups on 2026-12-05 (relaton/org-units-research ietf.md
# section 1), cut to whole records that cover every shape it holds: the body
# itself with the IESG and the IAB under it, the IRTF with two research groups
# under it, an area with a working group, a review team and a BOF concluded
# group under it, a directorate, a program under the IAB, a team, and a
# replaced working group with the successor its closing note names, in the
# order the register states them. No group is Dormant on that date, so no
# record states that status.
#
# The two vocabularies are the datatracker's own, as its name endpoints state
# them. The events and the roles are the responses of one query per group, and
# no query dates a role: the datatracker states a role by the person holding it
# and nothing else.
#
# The previous snapshot is the same register with the Crypto Forum Research
# Group still Proposed and with a BOF concluded group the later snapshot no
# longer states. The datatracker dates no conclusion in a record, and states the
# changes of state of a group only in the events of it, so the two facts the
# snapshot rule needs are stated on its records.
GROUPS = "fixtures/ietf-groups.json".freeze
GROUPS_EARLIER = "fixtures/ietf-groups-previous.json".freeze
STATES = "fixtures/ietf-group-states.json".freeze
TYPES = "fixtures/ietf-group-types.json".freeze
FETCHED_AT = "2026-12-05".freeze
FETCHED_EARLIER = "2026-11-05".freeze

EVENTS = %w[
  ietf-quic-state-transitions.json
  ietf-ufmrg-state-transitions.json
  ietf-ohttp-state-transitions.json
  ietf-ohttp-events.json
].freeze
ROLES = %w[ietf-quic-roles.json ietf-iesg-roles.json].freeze

def feed(path)
  File.read(path, encoding: "UTF-8")
end

def unit_of(units, acronym)
  units.find do |unit|
    unit.identifiers.any? { |identifier| identifier.notation == acronym }
  end
end

def statuses_of(unit)
  unit.status.map(&:status)
end

def parse(groups, at:, events: EVENTS, roles: ROLES, previous: [])
  queries = events.map { |name| feed("fixtures/#{name}") }
  holdings = roles.map { |name| feed("fixtures/#{name}") }
  Relaton::Org::Parsers::Ietf.parse(
    feed(groups),
    at: at,
    states: feed(STATES),
    types: feed(TYPES),
    events: queries,
    roles: holdings,
    previous: previous,
  )
end

describe Relaton::Org::Parsers::Ietf do
  let(:units) { parse(GROUPS, at: FETCHED_AT) }
  let(:quic) { unit_of(units, "quic") }

  it "states one record per group of the register that is a unit" do
    expect(units.length).to eq(14)
    expect(units.map(&:id).uniq.length).to eq(14)
  end

  it "sets aside the groups the exclusions scheme holds as rows that are not " \
     "units" do
    snapshot = described_class::Snapshot.new(feed(GROUPS), at: FETCHED_AT,
                                                           states: feed(STATES),
                                                           types: feed(TYPES))
    expect(snapshot.rows.length).to eq(15)
    expect(snapshot.set_aside).to eq(["ietf"])
    expect(snapshot.unit_rows.map do |row|
      row["acronym"]
    end).not_to include("ietf")
  end

  it "resolves the types the rulings place: the RFC Series Working Group, " \
     "the RFC Series Approval Board, and the record kept for what is not a " \
     "body" do
    schemes = Relaton::Org::Schemes
    expect(schemes.resolve(:kinds, "ietf", "edwg")).to eq("working-group")
    expect(schemes.resolve(:kinds, "ietf", "edappr")).to eq("board")
    expect(schemes.excluded?("ietf", "individ")).to be(true)
    expect(schemes.exclusion("ietf", "individ")).to eq("placeholders")
  end

  it "gives each unit the register URI of the acronym the datatracker gives " \
     "it" do
    expect(units.map(&:id)).to eq(
      %w[iesg irtf iab cfrg tsvdir quic stackevo ohttp oarh systers httpdir
         ufmrg wit sconepro].map do |acronym|
        "https://relaton.org/units/ietf/#{acronym}"
      end,
    )
  end

  it "reads the kind of each unit from its type, and from the acronym where " \
     "the datatracker types a unit as the body itself" do
    expect(units.map do |unit|
      [unit.identifiers.first.notation, unit.kind.concept, unit.kind.shared,
       unit.kind.duration]
    end).to eq(
      [
        ["iesg", "iesg", "steering-committee", "standing"],
        ["irtf", "irtf", "task-group", "time-bound"],
        ["iab", "iab", "board", "standing"],
        ["cfrg", "rg", "working-group", "time-bound"],
        ["tsvdir", "dir", "review-body", "standing"],
        ["quic", "wg", "working-group", "time-bound"],
        ["stackevo", "program", "program", "time-bound"],
        ["ohttp", "wg", "working-group", "time-bound"],
        ["oarh", "wg", "working-group", "time-bound"],
        ["systers", "team", "team", "standing"],
        ["httpdir", "review", "review-body", "standing"],
        ["ufmrg", "rg", "working-group", "time-bound"],
        ["wit", "area", "area", "standing"],
        ["sconepro", "wg", "working-group", "time-bound"],
      ],
    )
  end

  it "resolves every type it reads through the kinds scheme, and reports a " \
     "type no scheme knows instead of guessing one" do
    row = JSON.parse(feed(GROUPS)).find do |group|
      group["acronym"] == "quic"
    end
    row["type"] = "/api/v1/name/grouptypename/editorial/"
    unit = described_class.parse(JSON.generate([row]), at: FETCHED_AT,
                                                       states: feed(STATES),
                                                       types: feed(TYPES)).first
    expect(unit.kind.concept).to eq("editorial")
    expect(unit.diagnostics.map(&:to_s)).to eq(
      [
        "#{unit.id} kind.concept: kinds v2 (relaton/org/schemes/kinds.yaml): " \
        "ietf has no shared value for \"editorial\" at #{unit.id}",
        "#{unit.id} kind.shared: \"editorial\" is not a shared value of " \
        "kinds v2",
        "#{unit.id} kind.duration: nil is not a shared value of kinds v2",
      ],
    )
  end

  it "keeps the acronym as an identifier, with the number the datatracker " \
     "gives the group as the canonical one" do
    expect(quic.identifiers.map do |identifier|
      [identifier.scheme, identifier.notation, identifier.canonical]
    end).to eq([["acronym", "quic", nil], ["datatracker", "2161", true]])
  end

  it "names a unit as the datatracker names it" do
    expect(quic.names.map { |name| [name.language, name.text] })
      .to eq([["en", "QUIC"]])
    expect(unit_of(units, "wit").names.map(&:text))
      .to eq(["Web and Internet Transport"])
  end

  it "states the IETF itself as an organization over a root, and over a unit " \
     "the datatracker states is under the body's own record" do
    %w[iesg iab irtf].each do |acronym|
      parents = unit_of(units, acronym).parents
      expect(parents.map(&:unit)).to all(be_nil)
      expect(parents.map { |parent| parent.organization.ref })
        .to eq(["https://relaton.org/orgs/ietf"])
    end
  end

  it "states the chain of a working group: the IESG, its area, then the " \
     "group" do
    expect(unit_of(units, "wit").parents.map { |parent| parent.unit.ref })
      .to eq(["https://relaton.org/units/ietf/iesg"])
    %w[quic httpdir sconepro].each do |acronym|
      expect(unit_of(units, acronym).parents.map { |parent| parent.unit.ref })
        .to eq(["https://relaton.org/units/ietf/wit"])
    end
  end

  it "states a research group under the IRTF and a program under the IAB" do
    %w[cfrg ufmrg].each do |acronym|
      expect(unit_of(units, acronym).parents.map { |parent| parent.unit.ref })
        .to eq(["https://relaton.org/units/ietf/irtf"])
    end
    expect(unit_of(units, "stackevo").parents.map { |parent| parent.unit.ref })
      .to eq(["https://relaton.org/units/ietf/iab"])
  end

  it "states the parent of a group whose area the reading did not hold by " \
     "the number the datatracker gives it" do
    expect(units.map do |unit|
      parent = unit.parents.first&.unit
      [unit.identifiers.first.notation, parent && parent.ref, parent&.scheme,
       parent&.notation]
    end).to eq(
      [
        ["iesg", nil, nil, nil], ["irtf", nil, nil, nil],
        ["iab", nil, nil, nil],
        ["cfrg", "https://relaton.org/units/ietf/irtf", nil, nil],
        ["tsvdir", nil, "datatracker", "1324"],
        ["quic", "https://relaton.org/units/ietf/wit", nil, nil],
        ["stackevo", "https://relaton.org/units/ietf/iab", nil, nil],
        ["ohttp", nil, "datatracker", "1260"],
        ["oarh", nil, "datatracker", "1260"],
        ["systers", nil, "datatracker", "1008"],
        ["httpdir", "https://relaton.org/units/ietf/wit", nil, nil],
        ["ufmrg", "https://relaton.org/units/ietf/irtf", nil, nil],
        ["wit", "https://relaton.org/units/ietf/iesg", nil, nil],
        ["sconepro", "https://relaton.org/units/ietf/wit", nil, nil]
      ],
    )
  end

  it "states one assignment per change of state the datatracker dates, in " \
     "the order they happened" do
    expect(quic.status.map do |assignment|
      [assignment.status, assignment.valid.from, assignment.certainty,
       assignment.source.feed]
    end).to eq(
      [
        ["proposed", "2016-06-10T16:06:03Z", "stated",
         "ietf-datatracker-group"],
        ["proposed", "2016-08-22T14:50:28Z", "stated",
         "ietf-datatracker-group"],
        ["active", "2016-10-04T16:35:07Z", "stated", "ietf-datatracker-group"],
      ],
    )
  end

  it "maps every state it reads through the status scheme" do
    expect(units.map do |unit|
      [unit.identifiers.first.notation, statuses_of(unit)]
    end).to eq(
      [
        ["iesg", ["active"]], ["irtf", ["active"]], ["iab", ["active"]],
        ["cfrg", ["active"]], ["tsvdir", ["concluded"]],
        ["quic", %w[proposed proposed active]], ["stackevo", ["concluded"]],
        ["ohttp", %w[proposed proposed abandoned replaced]],
        ["oarh", ["replaced"]], ["systers", ["active"]],
        ["httpdir", ["active"]], ["ufmrg", %w[proposed active]],
        ["wit", ["active"]], ["sconepro", ["abandoned"]]
      ],
    )
  end

  it "dates no assignment of a group whose events it did not read" do
    %w[iesg cfrg stackevo sconepro].each do |acronym|
      assignment = unit_of(units, acronym).status.first
      expect(assignment.valid).to be_nil
      expect(assignment.source.at).to eq(FETCHED_AT)
    end
  end

  it "states one event per change of state, and the approval of a charter as " \
     "the event the datatracker describes" do
    expect(quic.events.map do |event|
      [event.type, event.date, event.certainty]
    end).to eq(
      [
        ["state-change", "2016-06-10T16:06:03Z", "stated"],
        ["state-change", "2016-08-22T14:50:28Z", "stated"],
        ["charter", "2016-10-04T16:35:07Z", "stated"],
      ],
    )
  end

  it "reads the type of an event from its type where the datatracker writes " \
     "markup in what it says, and from the first clause of what it says " \
     "where the scheme holds that clause" do
    changes = JSON.parse(feed("fixtures/ietf-quic-state-transitions.json"))
    descriptions = changes["objects"].to_h do |record|
      [record["time"], record["desc"]]
    end
    expect(quic.events.map do |event|
      [descriptions[event.date], event.type]
    end).to eq(
      [
        ["Group created in state BOF", "state-change"],
        ["State changed to <b>Proposed</b> from BOF", "state-change"],
        ["Charter approved, group active", "charter"],
      ],
    )
  end

  it "states who made each change, by the reference the datatracker gives " \
     "them" do
    actor = "---\nref: https://datatracker.ietf.org/api/v1/person/person/" \
            "108756/\n"
    expect(quic.events.map { |event| event.actor.to_yaml }).to eq([actor] * 3)
    expect(unit_of(units, "ufmrg").events.map do |event|
      event.actor.ref
    end).to all(end_with("/person/20209/"))
  end

  it "names the IESG as the body that approved the charter of a working " \
     "group, and the IRSG as the one that approved the charter of a research " \
     "group" do
    expect(quic.events.last.decided_by.to_yaml).to eq(
      "---\nref: https://relaton.org/units/ietf/iesg\nabbreviation: IESG\n",
    )
    charter = unit_of(units, "ufmrg").events.last
    expect(charter.type).to eq("charter")
    expect(charter.decided_by.to_yaml).to eq(
      "---\nref: https://relaton.org/units/ietf/irsg\nabbreviation: IRSG\n",
    )
    expect(quic.events.first.decided_by).to be_nil
  end

  it "cites the charter a charter approval approved as the decision of the " \
     "event" do
    expect(quic.events.last.decision.to_yaml).to eq(
      "---\nref: https://datatracker.ietf.org/api/v1/doc/document/" \
      "charter-ietf-quic/\nidentifier: charter-ietf-quic\n",
    )
    expect(quic.events.first.decision).to be_nil
  end

  it "carries no event the event types scheme holds no type for" do
    ohttp = unit_of(units, "ohttp")
    read = JSON.parse(feed("fixtures/ietf-ohttp-events.json"))["objects"]
    expect(read.map { |record| record["type"] }).to include("info_changed",
                                                            "sent_notification")
    expect(ohttp.events.length).to eq(5)
    expect(ohttp.events.map(&:type))
      .to eq(%w[state-change state-change state-change state-change
                replacement])
  end

  it "keeps a replaced group as replaced and names the successor its closing " \
     "note states" do
    ohttp = unit_of(units, "ohttp")
    expect(statuses_of(ohttp).last).to eq("replaced")
    expect(ohttp.events.last.successors.map do |successor|
      [successor.ref, successor.scheme, successor.notation]
    end).to eq([["https://relaton.org/units/ietf/oarh", "acronym", "oarh"]])
  end

  it "keeps a group the register states as replaced with no successor where " \
     "no closing note was read" do
    oarh = unit_of(units, "oarh")
    expect(statuses_of(oarh)).to eq(["replaced"])
    expect(oarh.events).to be_empty
  end

  it "holds the charter of a group with the date of its approval where the " \
     "events state it" do
    expect(quic.charter.to_yaml).to eq(
      "---\ndocument:\n  ref: https://datatracker.ietf.org/api/v1/doc/" \
      "document/charter-ietf-quic/\n  identifier: charter-ietf-quic\n" \
      "valid:\n  from: '2016-10-04T16:35:07Z'\n",
    )
    expect(unit_of(units, "cfrg").charter.valid).to be_nil
    expect(unit_of(units, "httpdir").charter).to be_nil
  end

  it "holds a chair, a secretary and an area director as posts, and dates no " \
     "term the datatracker dates not" do
    expect(quic.posts.map do |post|
      [post.role, post.holder.ref, post.term]
    end).to eq(
      [
        ["area-director", "https://datatracker.ietf.org/api/v1/person/person/" \
                          "104331/", nil],
        ["chair", "https://datatracker.ietf.org/api/v1/person/person/126082/",
         nil],
        ["chair", "https://datatracker.ietf.org/api/v1/person/person/122812/",
         nil],
      ],
    )
    expect(quic.members).to be_empty
  end

  it "holds a delegate and a liaison as memberships of their role" do
    iesg = unit_of(units, "iesg")
    expect(iesg.posts.map(&:role).tally).to eq("area-director" => 14,
                                               "chair" => 1)
    expect(iesg.members.map(&:role).tally).to eq("delegate" => 3,
                                                 "liaison" => 2)
    expect(iesg.posts.first.holder.ref)
      .to eq("https://datatracker.ietf.org/api/v1/person/person/122661/")
    expect(iesg.members.first.member.ref)
      .to eq("https://datatracker.ietf.org/api/v1/person/person/108756/")
    expect(iesg.members.map(&:valid)).to all(be_nil)
  end

  it "reads the facts of every record from the feeds, named with the digest " \
     "of what each held" do
    expect(quic.sources.map do |source|
      [source.feed, source.at, source.sha256]
    end).to eq(
      [
        ["ietf-datatracker-group", FETCHED_AT,
         Digest::SHA256.hexdigest(feed(GROUPS))],
        ["ietf-datatracker-group-state", FETCHED_AT,
         Digest::SHA256.hexdigest(feed(STATES))],
        ["ietf-datatracker-group-type", FETCHED_AT,
         Digest::SHA256.hexdigest(feed(TYPES))],
        ["ietf-datatracker-group-event", FETCHED_AT,
         Digest::SHA256.hexdigest(feed("fixtures/ietf-quic-state-transitions.json"))],
        ["ietf-datatracker-group-role", FETCHED_AT,
         Digest::SHA256.hexdigest(feed("fixtures/ietf-quic-roles.json"))],
      ],
    )
    expect(quic.sources.last.page).to eq(
      "https://datatracker.ietf.org/api/v1/group/role/?format=json&group=2161",
    )
    expect(unit_of(units, "iesg").sources.map(&:feed))
      .to eq(%w[ietf-datatracker-group ietf-datatracker-group-state
                ietf-datatracker-group-type ietf-datatracker-group-role])
    expect(unit_of(units, "systers").sources.length).to eq(3)
  end

  it "reports nothing on any record, because the schemes hold all they " \
     "state" do
    expect(units.flat_map(&:diagnostics)).to be_empty
    expect(unit_of(units, "stackevo").kind.to_yaml).to eq(
      "---\nscheme: ietf\nconcept: program\nshared: program\nduration: " \
      "time-bound\n",
    )
  end

  it "carries a state no scheme knows and reports it, instead of dropping it" do
    row = JSON.parse(feed(GROUPS)).find { |group| group["acronym"] == "quic" }
    row["state"] = "/api/v1/name/groupstatename/dissolved/"
    unit = described_class.parse(JSON.generate([row]), at: FETCHED_AT,
                                                       states: feed(STATES),
                                                       types: feed(TYPES)).first
    expect(unit.status.first.status).to eq("dissolved")
    expect(unit.diagnostics.map(&:to_s)).to eq(
      ["#{unit.id} status[0]: \"dissolved\" is not a shared value of " \
       "status v2"],
    )
  end

  describe "a snapshot read against the previous one" do
    let(:previous) do
      parse(GROUPS_EARLIER, at: FETCHED_EARLIER, events: [], roles: [])
    end
    let(:snapshot) { parse(GROUPS, at: FETCHED_AT, previous: previous) }

    it "states one record for each unit of the two snapshots" do
      expect(snapshot.length).to eq(15)
    end

    it "states the event of a state the snapshot states differently, dated " \
       "by the snapshot and stated by the datatracker" do
      cfrg = unit_of(snapshot, "cfrg")
      event = cfrg.events.last
      expect(statuses_of(cfrg)).to eq(%w[proposed active])
      expect([event.type, event.date, event.certainty])
        .to eq(["state-change", FETCHED_AT, "stated"])
      expect(event.decision.identifier).to eq(
        "previous sha256:#{Digest::SHA256.hexdigest(feed(GROUPS_EARLIER))}; " \
        "current sha256:#{Digest::SHA256.hexdigest(feed(GROUPS))}",
      )
      expect(cfrg.status.first.certainty).to eq("stated")
      expect(cfrg.sources.map(&:at)).to all(eq(FETCHED_AT))
    end

    it "concludes a unit the snapshot no longer states, with the certainty " \
       "of the inference" do
      concluded = unit_of(snapshot, "msp")
      event = concluded.events.last
      expect([event.type, event.date, event.certainty])
        .to eq(["conclusion", FETCHED_AT, "inferred"])
      expect(statuses_of(concluded)).to eq(%w[abandoned concluded])
      expect(concluded.status.last.valid.from).to eq(FETCHED_AT)
      expect(concluded.sources.map(&:at))
        .to eq([FETCHED_EARLIER, FETCHED_EARLIER, FETCHED_EARLIER,
                FETCHED_AT])
    end

    it "adds nothing to a unit whose changes of state the snapshot states " \
       "itself" do
      stated = unit_of(snapshot, "quic")
      expect(statuses_of(stated)).to eq(%w[proposed proposed active])
      expect(stated.events.map(&:type))
        .to eq(%w[state-change state-change charter])
      expect(stated.sources.map(&:at)).to all(eq(FETCHED_AT))
    end

    it "concludes a unit once, across the snapshots that keep missing it" do
      again = parse(GROUPS, at: "2026-12-06", events: [], roles: [],
                            previous: snapshot)
      concluded = unit_of(again, "msp")
      expect(concluded.events.map(&:type)).to eq(%w[conclusion])
      expect(statuses_of(concluded)).to eq(%w[abandoned concluded])
      expect(concluded.sources.map(&:at))
        .to eq([FETCHED_EARLIER, FETCHED_EARLIER, FETCHED_EARLIER,
                FETCHED_AT])
    end

    it "reports nothing on any record of the two snapshots" do
      expect(snapshot.flat_map(&:diagnostics)).to be_empty
    end
  end

  describe "the register it writes" do
    it "writes one YAML file per unit, named by the acronym the datatracker " \
       "gives it, that reads back as the record" do
      Dir.mktmpdir do |dir|
        paths = described_class.write(units, dir)
        expect(paths.map { |path| File.basename(path) }).to eq(
          %w[iesg.yaml irtf.yaml iab.yaml cfrg.yaml tsvdir.yaml quic.yaml
             stackevo.yaml ohttp.yaml oarh.yaml systers.yaml httpdir.yaml
             ufmrg.yaml wit.yaml sconepro.yaml],
        )
        read = Relaton::Org::Unit.from_yaml(File.read(paths.first))
        expect(read.to_yaml).to eq(unit_of(units, "iesg").to_yaml)
      end
    end
  end
end
