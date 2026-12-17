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

  # ISO 690:2021 8.11.1: the designation leads the title, and nothing
  # else names the standard again
  it "renders ISO 9001:2015 with its designation leading the title" do
    expect(render(iso9001)).to eq(
      "INTERNATIONAL ORGANIZATION FOR STANDARDIZATION (ISO). " \
      "_ISO 9001:2015 Quality management systems - Requirements_. 5th ed. " \
      "Geneva: International Organization for Standardization, 2015. " \
      "© 2015 ISO. Available from: https://www.iso.org/standard/62085.html. " \
      "Obsoletes: 2008. ISO 9001:2008. Obsoletes: 2009. " \
      "ISO 9001:2008/Cor 1:2009. Obsoleted by: 2026. ISO 9001:2026. " \
      "Updated by: 2024. ISO 9001:2015/Amd 1:2024.",
    )
  end

  it "renders RFC 8446 with its designation leading the title, its status " \
     "bare, and no report number" do
    expect(render(rfc8446)).to eq(
      "E. Rescorla and INTERNET ENGINEERING TASK FORCE (IETF). " \
      "_RFC 8446 The Transport Layer Security (TLS) Protocol Version 1.3_. " \
      "PROPOSED STANDARD. RFC Publisher, 2018. _RFC_, no. 8446. " \
      "https://doi.org/10.17487/RFC8446. " \
      "Available from: https://www.rfc-editor.org/info/rfc8446. " \
      "Updates: RFC5705. Updates: RFC6066. Obsoleted by: RFC9846.",
    )
  end

  it "leads APA with the primary identifier only" do
    expect(render(iso9001, style: "apa")).to start_with(
      "ISO 9001:2015. (2015). Quality management systems - Requirements. ",
    )
    expect(render(rfc8446, style: "apa")).to start_with(
      "RFC 8446. (2018). The Transport Layer Security (TLS) Protocol " \
      "Version 1.3.",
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

  it "leads with the primary identifier over an earlier non-primary one" do
    model = item("standard", <<~XML)
      <docidentifier type="X">X 1</docidentifier>
      <docidentifier type="X" primary="true">X 1:2020</docidentifier>
    XML
    expect(render(model)).to eq "_X 1:2020 A title_. 2020."
  end

  # 8.11.1.2: a joint publication shows every primary identifier,
  # separated by "|"
  it "leads with every primary identifier of a joint standard" do
    model = item("standard", <<~XML)
      <docidentifier type="X" primary="true">X 1:2020</docidentifier>
      <docidentifier type="Y">Y 1</docidentifier>
      <docidentifier type="Z" primary="true">Z 1:2020</docidentifier>
    XML
    expect(render(model)).to eq "_X 1:2020 | Z 1:2020 A title_. 2020."
  end

  it "renders a joint ISO/CIE standard in the ISO-first order" do
    model = item("standard", <<~XML)
      <docidentifier type="ISO" primary="true">ISO 11664-4:2008</docidentifier>
      <docidentifier type="iso-reference">ISO 11664-4:2008(E)</docidentifier>
      <docidentifier type="CIE" primary="true">CIE S 014-4/E:2007</docidentifier>
    XML
    expect(render(model)).to eq(
      "_ISO 11664-4:2008(E) | CIE S 014-4/E:2007 A title_. 2020.",
    )
  end

  it "renders a joint ISO/CIE standard in the CIE-first order" do
    model = item("standard", <<~XML)
      <docidentifier type="CIE" primary="true">CIE S 014-4/E:2007</docidentifier>
      <docidentifier type="ISO" primary="true">ISO 11664-4:2008(E)</docidentifier>
    XML
    expect(render(model)).to eq(
      "_CIE S 014-4/E:2007 | ISO 11664-4:2008(E) A title_. 2020.",
    )
  end

  it "leads with the first identifier of a standard when none is primary" do
    model = item("standard", <<~XML)
      <docidentifier type="X">X 1</docidentifier>
      <docidentifier type="X">X 2</docidentifier>
    XML
    expect(render(model)).to eq "_X 1 A title_. 2020."
  end

  it "keeps every identifier of a book" do
    model = item("book", <<~XML)
      <docidentifier type="ISBN" primary="true">978-0-00-000000-0</docidentifier>
      <docidentifier type="DOI">10.1000/1</docidentifier>
    XML
    expect(render(model)).to include("978-0-00-000000-0")
      .and include("10.1000/1")
  end

  it "cites an ISSN beside a standard's designation" do
    model = item("standard", <<~XML)
      <docidentifier type="ISO" primary="true">ISO 1:2020</docidentifier>
      <docidentifier type="ISSN">1041-5653</docidentifier>
    XML
    expect(render(model)).to eq "_ISO 1:2020 A title_. 2020. ISSN 1041-5653."
  end

  it "does not render a report number for a standard" do
    model = item("standard", <<~XML)
      <docidentifier type="X" primary="true">X 9001</docidentifier>
      <docnumber>9001</docnumber>
    XML
    expect(render(model)).not_to include("Report no.")
  end

  # ISO 690:2021 has no report number element (7.9 is numeration and
  # pagination): a technical report is cited by its identifier
  it "cites a technical report by its identifier, never a report number" do
    model = item("techreport", <<~XML)
      <docidentifier type="X" primary="true">X 9001</docidentifier>
      <docnumber>9001</docnumber>
    XML
    expect(render(model)).to eq "_A title_. 2020. X 9001."
  end

  it "reads a symbol item type as the standard type" do
    model = item("standard", <<~XML)
      <docidentifier type="X">X 9001</docidentifier>
      <docidentifier type="X" primary="true">X 9001:2020</docidentifier>
      <docnumber>9001</docnumber>
    XML
    model.type = :standard
    expect(render(model)).to eq "_X 9001:2020 A title_. 2020."
  end
end
