# frozen_string_literal: true

require "json"
require "tmpdir"
require "relaton/org"

# The conversion of four records of the organizational register of relaton, as
# the register holds them: a unit with an organization parent, a unit that
# merged into another, a unit two units hold jointly, and a unit two
# organizations hold jointly.
REGISTER = "fixtures/register"

RSpec.describe Relaton::CommonProfile::Converters::FromRegister do
  around do |example|
    Dir.mktmpdir do |dir|
      @out = dir
      example.run
    end
  end

  let(:out) { @out }
  let(:report) { described_class.convert(REGISTER, out) }

  def document_of(body, key)
    report
    JSON.parse(File.read(File.join(out, body, "#{key}.jsonld")))
  end

  it "writes one document per record, at the path its uid states" do
    expect(report.written.map { |path| path.delete_prefix("#{out}/") }.sort)
      .to eq(["bipm/ccl-cctf-wgfs.jsonld", "cen/1001498.jsonld",
              "itu-t/sg9.jsonld", "itu-t/tsag.jsonld"])
  end

  it "states the uid of the unit as the identifier of the document" do
    expect(document_of("itu-t", "tsag")["@id"])
      .to eq("https://relaton.org/units/itu-t/tsag")
  end

  it "carries the names, the abbreviation, the kind and the status of a unit" do
    document = document_of("itu-t", "tsag")
    information = document["information"].first
    expect(information["name"]).to eq(
      "@value" => "Telecommunication Standardization Advisory Group",
      "@language" => "en",
    )
    expect(information["abbrevName"]).to eq("@value" => "TSAG",
                                            "@language" => "en")
    expect(information["validity"]).to eq("@type" => "Validity",
                                          "validFrom" => "2025",
                                          "validTo" => "2028")
    expect(document["relaton:identifiers"]).to eq(
      [{ "@type" => "Identifier", "notation" => "TSAG" }],
    )
    expect(document["relaton:kind"]).to eq(
      "@type" => "Kind", "concept" => "Telecommunication Standardization " \
                                      "Advisory Group",
      "shared" => "advisory-group", "duration" => "standing", "scheme" => "itu"
    )
    expect(document["relaton:status"].map { |status| status["value"] })
      .to eq(%w[active active])
    expect(document["relaton:status"].first)
      .to include("certainty" => "inferred",
                  "validity" => { "@type" => "Validity", "validFrom" => "2022",
                                  "validTo" => "2024" })
  end

  it "carries the provenance of a unit, with the digest of each reading" do
    source = document_of("itu-t", "tsag")["relaton:sources"].first
    expect(source).to eq(
      "@type" => "Source", "feed" => "itu-t-studygroups",
      "page" => "https://www.itu.int/en/ITU-T/studygroups/Pages/default.aspx",
      "at" => "2026-12-07T03:02:34Z",
      "sha256" => "421b86bf05766f5cdede1eb0246bbd02ecf8c22b001700266" \
                  "ddf7e240ec64318"
    )
  end

  it "states the organization a unit is a part of" do
    expect(document_of("itu-t", "tsag")["parentOrganization"])
      .to eq(["https://relaton.org/orgs/itu-t"])
  end

  it "states the unit a unit is a part of, and each of several parents" do
    expect(document_of("bipm", "ccl-cctf-wgfs")["parentOrganization"])
      .to eq(["https://relaton.org/units/bipm/ccl",
              "https://relaton.org/units/bipm/cctf"])
    expect(document_of("cen", "1001498")["parentOrganization"])
      .to eq(["https://relaton.org/orgs/cen", "https://relaton.org/orgs/clc"])
  end

  it "states one information entry per interval the names held for" do
    entries = document_of("itu-t", "sg9")["information"]
    expect(entries.length).to eq(2)
    expect(entries[0]["name"]).to eq("@value" => "Study Group 9",
                                     "@language" => "en")
    expect(entries[0]["validity"]).to eq("@type" => "Validity",
                                         "validFrom" => "2025",
                                         "validTo" => "2028")
    expect(entries[1]["name"]).to eq("@value" => "Broadband cable & TV",
                                     "@language" => "en")
  end

  it "states the organization a merger states the unit merged into" do
    document = document_of("itu-t", "sg9")
    expect(document["relaton:successor"])
      .to eq(["https://relaton.org/units/itu-t/sg21"])
    expect(document["relaton:predecessor"]).to be_nil
    expect(document["relaton:dissolvedOn"]).to be_nil
  end

  it "states the date a conclusion states the unit was dissolved on" do
    source = File.join(REGISTER, "itu-t", "tsag.yaml")
    record = Relaton::Org::Unit.from_yaml(File.read(source, encoding: "UTF-8"))
    record.events << Relaton::Org::Unit::Event.new(type: "conclusion",
                                                   date: "2024-10-31")
    dir = File.join(out, "register")
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "concluded.yaml"), record.to_yaml)
    described_class.convert(dir, File.join(out, "documents"))
    document = JSON.parse(File.read(File.join(out, "documents", "itu-t",
                                              "tsag.jsonld")))
    expect(document["relaton:dissolvedOn"]).to eq("2024-10-31")
  end

  it "leaves a record whose uid is not a unit's out, and reports it" do
    dir = File.join(out, "no-uid")
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "no-uid.yaml"), "---\nnames:\n- text: Acme\n")
    report = described_class.convert(dir, File.join(out, "documents"))
    expect(report.written).to be_empty
    expect(report.set_aside).to eq("records stating no uid" => 1)
  end

  it "writes a unit of a governing organ as a division, and others as groups" do
    expect(document_of("itu-t", "tsag")["information"].first["type"])
      .to eq("group")
    expect(document_of("cen", "1001498")["information"].first["type"])
      .to eq("group")
  end

  it "counts what it set aside and what it deferred" do
    # The four status assignments that state a period, and the seven facts
    # that state a source of their own.
    expect(report.set_aside).to eq(
      "sdo agents" => 4, "record bookkeeping" => 4,
      "sources stated per fact" => 7,
      "status periods" => 4,
      "replacement events" => 1
    )
    expect(report.deferred).to eq("posts" => 12, "charters" => 1)
    expect(report.to_s).to eq(
      "Wrote 4 organization documents\n" \
      "Set aside: sdo agents 4, record bookkeeping 4, sources stated per " \
      "fact 7, replacement events 1, status periods 4\n" \
      "Deferred: charters 1, posts 12",
    )
  end

  it "counts a unit whose record states no name, and writes no entry for it" do
    source = File.join(REGISTER, "itu-t", "tsag.yaml")
    record = Relaton::Org::Unit.from_yaml(File.read(source, encoding: "UTF-8"))
    record.names.clear
    dir = File.join(out, "nameless")
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "nameless.yaml"), record.to_yaml)
    report = described_class.convert(dir, File.join(out, "documents"))
    expect(report.set_aside).to include("records stating no name" => 1)
    document = JSON.parse(File.read(File.join(out, "documents", "itu-t",
                                              "tsag.jsonld")))
    expect(document).not_to have_key("information")
  end

  it "writes documents the profile reads back without loss" do
    report.written.each do |path|
      written = File.read(path, encoding: "UTF-8")
      read = Relaton::CommonProfile::Organization.from_json(written)
      expect(read.validate).to be_empty
      expect(read.to_json(pretty: true)).to eq(written)
    end
  end
end
