# frozen_string_literal: true

require "digest"
require "json"
require "tmpdir"

# The register of groups the W3C API stated on 2026-12-09, cut to one page of
# references (the first of seventeen the API counted at twenty a page) and to
# whole responses that cover every shape it holds: a working group with the
# charter it works under and the date the charter ends, a community group with
# a date of creation and no charter, an interest group with both, a task force
# whose record states no type and whose kind the path of its URI states, the
# Advisory Board the register holds beside the groups, whose record states no
# type and no date at all, and the business group the register holds one of.
#
# Two responses are derived from the real ones, and state on them the one fact
# each carries: the response of the working group with the closure the API
# states of every group, which no group held on that date, and the response of
# the task force with the parent the API states where a group holds one, which
# it stated none on that date.
#
# The page names twenty groups and the reading reads six of them, four of
# which the page names, so the reading holds the two it read that the page
# does not name behind the ones it does, and the sixteen it did not read
# beside them.
W3C_PAGE = "w3c-groups-page.json"
W3C_GROUPS = %w[
  w3c-group-wg-ag.json
  w3c-group-cg-a11yedge.json
  w3c-group-ig-chinese-web.json
  w3c-group-tf-wcag-act.json
  w3c-group-other-ab.json
  w3c-group-bg-publishingbg.json
].freeze
W3C_CLOSED = "w3c-group-wg-ag-closed.json"
W3C_WITH_PARENT = "w3c-group-tf-wcag-act-up.json"
W3C_FETCHED_AT = "2026-12-09"

describe Relaton::Org::Parsers::W3c do
  def fixture(name)
    feed("fixtures/#{name}")
  end

  def parse(groups = W3C_GROUPS, pages: [W3C_PAGE], at: W3C_FETCHED_AT,
            previous: [])
    described_class.parse(pages.map { |name| fixture(name) },
                          groups.map { |name| fixture(name) },
                          at: at, previous: previous)
  end

  let(:units) { parse }
  let(:ag) { unit_of(units, "ag") }
  let(:act) { unit_of(units, "wcag-act") }

  it "states one record per response the reading read" do
    expect(units.length).to eq(6)
    expect(units.map(&:id).uniq.length).to eq(6)
  end

  it "orders the records by the page that names the groups and holds the " \
     "rest behind them" do
    expect(units.map do |unit|
      unit.identifiers.find do |identifier|
        identifier.scheme == "w3c-shortname"
      end.notation
    end).to eq(%w[a11yedge wcag-act ag ab chinese-web publishingbg])
  end

  it "gives each unit the register URI of the path the API gives it, the " \
     "type and the shortname joined by a hyphen" do
    expect(units.map(&:id)).to eq(
      %w[cg-a11yedge tf-wcag-act wg-ag other-ab ig-chinese-web
         bg-publishingbg].map do |path|
        "https://relaton.org/units/w3c/#{path}"
      end,
    )
  end

  it "reads the kind of each unit from the type the API states, from the " \
     "path of its URI where it states none, and from the shortname where " \
     "the path states no word" do
    expect(units.map do |unit|
      [unit.kind.scheme, unit.kind.concept, unit.kind.shared,
       unit.kind.duration]
    end).to eq(
      [
        ["w3c", "community group", "working-group", "standing"],
        ["w3c", "Task force", "task-group", "time-bound"],
        ["w3c", "working group", "working-group", "time-bound"],
        ["w3c", "ab", "advisory-board", "standing"],
        ["w3c", "interest group", "forum", "time-bound"],
        ["w3c", "business group", "forum", "standing"],
      ],
    )
  end

  it "identifies each unit by the shortname the API gives it and by the " \
     "number it gives it" do
    expect(units.map do |unit|
      unit.identifiers.map(&:notation)
    end).to eq(
      [%w[a11yedge 138124], %w[wcag-act 93339], %w[ag 35422], %w[ab 7756],
       %w[chinese-web 109611], %w[publishingbg 97159]],
    )
    expect(ag.identifiers.map(&:canonical)).to eq([true, nil])
  end

  it "states the one name the API states, in English" do
    expect(ag.names.map { |name| [name.language, name.text] }).to eq(
      [["en", "Accessibility Guidelines Working Group"]],
    )
  end

  it "states the status the API states, with the certainty of a statement" do
    expect(units.flat_map { |unit| statuses_of(unit) }.uniq).to eq(["active"])
    expect(ag.status.map(&:certainty)).to eq(["stated"])
  end

  it "cites the response of the group as the source of the facts its record " \
     "states" do
    expect(ag.sources.map do |source|
      [source.feed, source.page, source.at, source.sha256]
    end).to eq(
      [["w3c-api-groups", "https://api.w3.org/groups/wg/ag",
        W3C_FETCHED_AT, Digest::SHA256.hexdigest(fixture(W3C_GROUPS[0]))]],
    )
  end

  it "states the body itself as the parent of a group the API states no " \
     "parent of" do
    expect(ag.parents.map do |parent|
      [parent.organization&.ref, parent.organization&.abbreviation,
       parent.unit&.ref]
    end).to eq([["https://relaton.org/orgs/w3c", "W3C", nil]])
  end

  it "states the group the API states a parent of as its parent" do
    with_parent = described_class.parse(
      [fixture(W3C_PAGE)],
      [fixture(W3C_WITH_PARENT)],
      at: W3C_FETCHED_AT,
    ).first
    expect(with_parent.parents.map { |parent| parent.unit&.ref }).to eq(
      ["https://relaton.org/units/w3c/wg-ag"],
    )
  end

  it "states the charter the API names as in force, with the end the API " \
     "states of it, and none where the group holds no charter" do
    expect(ag.charter.document.ref).to eq(
      "https://api.w3.org/groups/wg/ag/charters/492",
    )
    expect(ag.charter.valid.to).to eq("2026-10-28")
    expect(unit_of(units, "a11yedge").charter).to be_nil
  end

  it "dates the formation of a group by the date the API states of its " \
     "creation, and by the date it states the group began where it states " \
     "no creation" do
    expect(units.map do |unit|
      [unit.events.first.type, unit.events.first.date,
       unit.events.first.date_certainty]
    end).to eq(
      [
        ["formation", "2022-05-26", "stated"],
        ["formation", "2016-08-31", "stated"],
        ["formation", "1997-10-06", "stated"],
        ["formation", nil, nil],
        ["formation", "2018-09-11", "stated"],
        ["formation", "2017-02-11", "stated"],
      ],
    )
  end

  it "dates the formation of an interest group by its creation and not by " \
     "the date its charter began" do
    expect(unit_of(units, "chinese-web").events.first.date)
      .to eq("2018-09-11")
  end

  it "states the end the API dates where it states a group closed, and no " \
     "end where it states a group open" do
    closed = described_class.parse([fixture(W3C_PAGE)], [fixture(W3C_CLOSED)],
                                   at: W3C_FETCHED_AT).first
    expect(closed.status.map(&:status)).to eq(["concluded"])
    expect(closed.events.map(&:type)).to eq(%w[formation conclusion])
    expect(closed.events.last.date).to eq("2026-10-28")
    expect(units.flat_map { |unit| unit.events.map(&:type) })
      .not_to include("conclusion")
  end

  it "states nothing a scheme does not support" do
    expect(units.flat_map(&:diagnostics)).to be_empty
  end

  it "holds the groups the pages name whose response the reading did not " \
     "read beside the records" do
    snapshot = described_class::Snapshot.new([fixture(W3C_PAGE)], [],
                                             at: W3C_FETCHED_AT)
    expect(snapshot.hrefs.length).to eq(20)
    expect(snapshot.unread.length).to eq(20)
    snapshot = described_class::Snapshot.new(
      [fixture(W3C_PAGE)],
      W3C_GROUPS.map { |name| fixture(name) },
      at: W3C_FETCHED_AT,
    )
    expect(snapshot.unread.length).to eq(16)
    expect(snapshot.unread).not_to include("https://api.w3.org/groups/wg/ag")
  end

  it "keeps the history a previous record held where the register states " \
     "the same status" do
    again = parse(previous: parse)
    expect(again.map { |unit| unit.status.length }.uniq).to eq([1])
    expect(again.map { |unit| unit.events.length }.uniq).to eq([1])
  end

  it "concludes a group the register no longer names" do
    rest = W3C_GROUPS - ["w3c-group-other-ab.json"]
    dropped = parse(rest, previous: parse).find do |unit|
      unit.id == "https://relaton.org/units/w3c/other-ab"
    end
    expect(dropped.status.last.status).to eq("concluded")
    expect(dropped.status.last.certainty).to eq("inferred")
    expect(dropped.status.last.valid.from).to eq(W3C_FETCHED_AT)
    expect(dropped.status.first.valid.to).to eq(W3C_FETCHED_AT)
    expect(dropped.events.last.type).to eq("conclusion")
    expect(dropped.events.last.decision.identifier).to include(
      "previous sha256:#{Digest::SHA256.hexdigest(fixture(W3C_GROUPS[4]))}",
    )
    expect(dropped.diagnostics).to be_empty
  end

  it "writes one file per unit, named by the path the API gives it, that " \
     "reads back as the record" do
    Dir.mktmpdir do |dir|
      written = described_class.write(units, dir)
      expect(written.map { |path| File.basename(path) }).to eq(
        %w[cg-a11yedge.yaml tf-wcag-act.yaml wg-ag.yaml other-ab.yaml
           ig-chinese-web.yaml bg-publishingbg.yaml],
      )
      expect(Relaton::Org::Unit.from_yaml(File.read(written[2],
                                                    encoding: "UTF-8")).id)
        .to eq("https://relaton.org/units/w3c/wg-ag")
    end
  end
end
