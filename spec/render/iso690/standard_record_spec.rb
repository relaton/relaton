# frozen_string_literal: true

require_relative "../spec_helper"
require "relaton/bib"
require "relaton/iso"

RSpec.describe "standard record identifier and numeration" do
  def fixture(name)
    File.read(File.join(__dir__, "../fixtures/full_records", name))
  end

  def render(model, style: "author-date")
    Relaton::Render::Iso690::Renderer.render(model, style: style)
  end

  def bib(xml)
    Relaton::Bib::Item.from_xml(xml)
  end

  let(:iso9001) { Relaton::Iso::Item.from_yaml(fixture("iso-9001-2015.yaml")) }
  let(:rfc8446) { Relaton::Bib::Item.from_yaml(fixture("RFC8446.yaml")) }

  it "renders ISO 9001:2015 in ISO 690 with the primary identifier only" do
    expect(render(iso9001)).to eq(
      "INTERNATIONAL ORGANIZATION FOR STANDARDIZATION (ISO). " \
      "_Quality management systems - Requirements_. 5th ed. " \
      "Geneva: International Organization for Standardization, 2015. " \
      "ISO 9001:2015. Available from: https://www.iso.org/standard/62085.html.",
    )
  end

  it "renders RFC 8446 in ISO 690 without a report number or the DOI" do
    expect(render(rfc8446)).to eq(
      "E. Rescorla and INTERNET ENGINEERING TASK FORCE (IETF). " \
      "_The Transport Layer Security (TLS) Protocol Version 1.3_. " \
      "_RFC_, no. 8446. RFC Publisher, 2018. RFC 8446. " \
      "Available from: https://www.rfc-editor.org/info/rfc8446.",
    )
  end

  it "leads APA with the primary identifier only" do
    expect(render(iso9001, style: "apa")).to start_with(
      "ISO 9001:2015. (2015). Quality management systems - Requirements. ",
    )
    expect(render(rfc8446, style: "apa")).to start_with(
      "RFC 8446. (2018). The Transport Layer Security (TLS) Protocol " \
      "Version 1.3. ",
    )
  end

  def item(type, ids)
    bib(<<~XML)
      <bibitem type="#{type}">
        <title>A title</title>
        #{ids}
        <date type="published"><on>2020</on></date>
      </bibitem>
    XML
  end

  it "cites the primary identifier over an earlier non-primary one" do
    model = item("standard", <<~XML)
      <docidentifier type="X">X 1</docidentifier>
      <docidentifier type="X" primary="true">X 1:2020</docidentifier>
    XML
    expect(render(model)).to eq "_A title_. 2020. X 1:2020."
  end

  it "cites every primary identifier of a standard" do
    model = item("standard", <<~XML)
      <docidentifier type="X" primary="true">X 1:2020</docidentifier>
      <docidentifier type="Y">Y 1</docidentifier>
      <docidentifier type="Z" primary="true">Z 1:2020</docidentifier>
    XML
    expect(render(model)).to eq "_A title_. 2020. X 1:2020. Z 1:2020."
  end

  it "cites the first identifier of a standard when none is primary" do
    model = item("standard", <<~XML)
      <docidentifier type="X">X 1</docidentifier>
      <docidentifier type="X">X 2</docidentifier>
    XML
    expect(render(model)).to eq "_A title_. 2020. X 1."
  end

  it "keeps every identifier of a book" do
    model = item("book", <<~XML)
      <docidentifier type="ISBN" primary="true">978-0-00-000000-0</docidentifier>
      <docidentifier type="DOI">10.1000/1</docidentifier>
    XML
    expect(render(model)).to include("978-0-00-000000-0")
      .and include("10.1000/1")
  end

  it "does not render a report number for a standard" do
    model = item("standard", <<~XML)
      <docidentifier type="X" primary="true">X 9001</docidentifier>
      <docnumber>9001</docnumber>
    XML
    expect(render(model)).not_to include("Report no.")
  end

  it "keeps the report number of a technical report" do
    model = item("techreport", <<~XML)
      <docidentifier type="X" primary="true">X 9001</docidentifier>
      <docnumber>9001</docnumber>
    XML
    expect(render(model)).to include("Report no. 9001")
  end

  it "reads a symbol item type as the standard type" do
    model = item("standard", <<~XML)
      <docidentifier type="X">X 9001</docidentifier>
      <docidentifier type="X" primary="true">X 9001:2020</docidentifier>
      <docnumber>9001</docnumber>
    XML
    model.type = :standard
    expect(render(model)).to eq "_A title_. 2020. X 9001:2020."
  end
end
