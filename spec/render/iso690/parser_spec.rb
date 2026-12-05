# frozen_string_literal: true

require_relative "../spec_helper"
require "relaton/bib"
require "relaton/iso"

# The bidirectional model: a reference string is read back into the
# clause 7 elements in the clause 8 order of its resource type, and the
# elements re-render to the same string through the same template.
RSpec.describe Relaton::Render::Iso690::Parser do
  def parse(string, kind:)
    described_class.parse(string, kind: kind)
  end

  def render(model, style: "author-date")
    Relaton::Render::Iso690::Renderer.render(model, style: style)
  end

  def kind_of(type)
    Relaton::Render::Iso690::Kinds.kind_for(type)
  end

  def template_for(kind, style: "author-date")
    Relaton::Render::Iso690::Style.load(style).template_for(kind)
  end

  def round_trip(model, style: "author-date")
    kind = kind_of(model.type)
    string = render(model, style: style)
    result = parse(string, kind: kind)
    fields = result.fields
    rerendered = Relaton::Render::Iso690::Template
      .new(template_for(kind, style: style)).evaluate(fields)
    [string, result, rerendered]
  end

  describe "the standard's own examples" do
    it "reads a standard's designation-led title (8.11.1)" do
      r = parse(
        "INTERNATIONAL ORGANIZATION FOR STANDARDIZATION (ISO). " \
        "_ISO 690:2010 Information and documentation – Guidelines for " \
        "bibliographic references and citations to information resources._",
        kind: "standard",
      )
      expect(r.value(:creator)[:text])
        .to eq "INTERNATIONAL ORGANIZATION FOR STANDARDIZATION (ISO)"
      expect(r.value(:title)[:designation]).to eq "ISO 690:2010"
      expect(r.value(:title)[:title]).to eq(
        "Information and documentation – Guidelines for bibliographic " \
        "references and citations to information resources",
      )
      expect(r.residual).to be_empty
    end

    it "reads a standard's medium, status, date of citation — and reports " \
       "the subsidiary creator it does not model yet" do
      r = parse(
        "INTERNET ENGINEERING TASK FORCE (IETF). _RFC 3979: Intellectual " \
        "Property Rights in IETF Technology_ [online]. Best Current " \
        "Practice. S. BRADNER (ed.). 2005. Available from: " \
        "http://www.ietf.org/rfc/rfc3979.txt. [viewed 2012-06-18].",
        kind: "standard",
      )
      expect(r.value(:creator)[:text])
        .to eq "INTERNET ENGINEERING TASK FORCE (IETF)"
      expect(r.value(:title)[:designation]).to eq "RFC 3979"
      expect(r.value(:title)[:title])
        .to eq "Intellectual Property Rights in IETF Technology"
      expect(r.value(:medium)[:genre]).to eq "online"
      expect(r.value(:status)[:text]).to eq "Best Current Practice"
      expect(r.value(:date)[:year]).to eq "2005"
      expect(r.value(:location)[:uri])
        .to eq "http://www.ietf.org/rfc/rfc3979.txt"
      expect(r.value(:access)[:label]).to eq "viewed"
      expect(r.value(:access)[:date]).to eq "2012-06-18"
      expect(r.residual).to eq "S. BRADNER (ed.)"
    end

    it "reads a component part of a monograph (8.3) in any cited order" do
      r = parse(
        "JUTURU, Vijaya. _Type 2 Diabetes_. In: Kathleen KELLER (ed.). " \
        "Encyclopedia of Obesity. Vol. 2, pp. 158-59. " \
        "ISBN 978-1412952385. Sage Publications, 2008.",
        kind: "component_part",
      )
      expect(r.value(:creator)[:text]).to eq "JUTURU, Vijaya"
      expect(r.value(:title)[:title]).to eq "Type 2 Diabetes"
      expect(r.value(:component_part)[:host_creator])
        .to eq "Kathleen KELLER (ed.)"
      expect(r.value(:component_part)[:host_title])
        .to eq "Encyclopedia of Obesity"
      expect(r.value(:extent)[:volume]).to eq "2"
      expect(r.value(:extent)[:pages]).to eq "158-59"
      expect(r.value(:identifier)[:type]).to eq "ISBN"
      expect(r.value(:identifier)[:value]).to eq "978-1412952385"
      expect(r.value(:production)[:publisher]).to eq "Sage Publications"
      expect(r.value(:date)[:year]).to eq "2008"
      expect(r.residual).to be_empty
    end

    it "reads a component part within a serial (8.4) with no In:" do
      r = parse(
        "MYERS, Michael P., Jay YANG, and Per STAMPE. _Visualization and " \
        "functional analysis of a maxi-K channel (mSlo) fused to green " \
        "fluorescent protein (GFP)_ [online]. EJB: Electronic Journal of " \
        "Biotechnology. Valparaiso (Chile): Universidad Catolica de " \
        "Valparaiso, 15 December 1999, vol. 2, no. 3. ISSN 0717-3458. " \
        "Available from: http://www.ejbiotechnology.info/content/vol2/" \
        "issue3/full/3/3.pdf. [viewed 2016-06-28].",
        kind: "serial_part",
      )
      expect(r.value(:creator)[:text])
        .to eq "MYERS, Michael P., Jay YANG, and Per STAMPE"
      expect(r.value(:title)[:title]).to start_with "Visualization and"
      expect(r.value(:component_part)[:host_title])
        .to eq "EJB: Electronic Journal of Biotechnology"
      expect(r.value(:date)[:year]).to eq "1999"
      expect(r.value(:extent)[:volume]).to eq "2"
      expect(r.value(:extent)[:issue]).to eq "3"
      expect(r.value(:identifier)[:type]).to eq "ISSN"
      expect(r.value(:identifier)[:value]).to eq "0717-3458"
      expect(r.value(:location)[:uri])
        .to eq "http://www.ejbiotechnology.info/content/vol2/issue3/full/3/3.pdf"
      expect(r.value(:access)[:date]).to eq "2016-06-28"
    end
  end

  describe "render then parse" do
    def fixture(name)
      File.read(File.join(__dir__, "../fixtures/full_records", name))
    end

    def bib(xml)
      Relaton::Bib::Item.from_xml(xml)
    end

    it "reads a standard's rendered reference back into its elements" do
      model = Relaton::Iso::Item.from_yaml(fixture("iso-9001-2015.yaml"))
      string, result, rerendered = round_trip(model)
      expect(result.kind).to eq "standard"
      expect(result.value(:title)[:designation]).to eq "ISO 9001:2015"
      expect(result.value(:title)[:title])
        .to eq "Quality management systems - Requirements"
      expect(result.value(:edition)[:number]).to eq "5"
      expect(result.value(:production)[:place]).to eq "Geneva"
      expect(result.value(:production)[:publisher])
        .to eq "International Organization for Standardization"
      expect(result.value(:date)[:year]).to eq "2015"
      expect(result.value(:location)[:uri])
        .to eq "https://www.iso.org/standard/62085.html"
      expect(result.residual).to be_empty
      expect(rerendered).to eq string
    end

    it "reads an IETF standard's rendered reference: designation, status, " \
       "series with its number and the DOI" do
      model = Relaton::Bib::Item.from_yaml(fixture("RFC8446.yaml"))
      string, result, rerendered = round_trip(model)
      expect(result.value(:title)[:designation]).to eq "RFC 8446"
      expect(result.value(:status)[:text]).to eq "PROPOSED STANDARD"
      expect(result.value(:series)[:title]).to eq "RFC"
      expect(result.value(:series)[:number]).to eq "8446"
      expect(result.value(:identifier)[:type]).to eq "DOI"
      expect(result.value(:identifier)[:value])
        .to eq "https://doi.org/10.17487/RFC8446"
      expect(result.residual).to be_empty
      expect(rerendered).to eq string
    end

    it "reads a component part of a monograph" do
      model = bib(<<~XML)
        <bibitem type="inbook">
          <title>Type 2 Diabetes</title>
          <contributor><role type="author"/><person><name><surname>Juturu</surname><forename>Vijaya</forename></name></person></contributor>
          <relation type="includedIn">
            <bibitem>
              <title>Encyclopedia of Obesity</title>
              <contributor><role type="editor"/><person><name><surname>Keller</surname><forename>Kathleen</forename></name></person></contributor>
            </bibitem>
          </relation>
          <contributor><role type="publisher"/><organization><name>Sage Publications</name></organization></contributor>
          <date type="published"><on>2008</on></date>
          <extent><locality type="volume"><referenceFrom>2</referenceFrom></locality><locality type="page"><referenceFrom>158</referenceFrom><referenceTo>159</referenceTo></locality></extent>
          <docidentifier type="ISBN">978-1412952385</docidentifier>
        </bibitem>
      XML
      string, result, rerendered = round_trip(model)
      expect(result.value(:component_part)[:host_creator])
        .to eq "KELLER, Kathleen (ed.)"
      expect(result.value(:component_part)[:host_title])
        .to eq "Encyclopedia of Obesity"
      expect(result.value(:extent)[:volume]).to eq "2"
      expect(result.value(:extent)[:pages]).to eq "158–159"
      expect(result.residual).to be_empty
      expect(rerendered).to eq string
    end

    it "reads a component part within a serial" do
      model = bib(<<~XML)
        <bibitem type="article">
          <title>A part</title>
          <relation type="includedIn"><bibitem><title>Journal of Tests</title></bibitem></relation>
          <date type="published"><on>2020</on></date>
          <extent>
            <locality type="volume"><referenceFrom>12</referenceFrom></locality>
            <locality type="issue"><referenceFrom>3</referenceFrom></locality>
            <locality type="page"><referenceFrom>45</referenceFrom><referenceTo>52</referenceTo></locality>
          </extent>
        </bibitem>
      XML
      string, result, rerendered = round_trip(model)
      expect(result.value(:component_part)[:host_title])
        .to eq "Journal of Tests"
      expect(result.value(:extent)[:volume]).to eq "12"
      expect(result.value(:extent)[:issue]).to eq "3"
      expect(result.value(:extent)[:pages]).to eq "45–52"
      expect(result.residual).to be_empty
      expect(rerendered).to eq string
    end

    it "reads a web page's date of revision and date of citation" do
      model = bib(<<~XML)
        <bibitem type="webpage">
          <title>A page</title>
          <date type="published"><on>2020</on></date>
          <date type="updated"><on>2021-06</on></date>
          <date type="accessed"><on>2022-09-03</on></date>
          <uri type="src">https://example.org/page</uri>
        </bibitem>
      XML
      string, result, rerendered = round_trip(model)
      expect(result.value(:updated)[:date]).to eq "2021-06"
      expect(result.value(:access)[:date]).to eq "September 3, 2022"
      expect(result.value(:location)[:uri]).to eq "https://example.org/page"
      expect(result.residual).to be_empty
      expect(rerendered).to eq string
    end

    it "reads a monograph's book form" do
      model = bib(<<~XML)
        <bibitem type="book">
          <title>Fowler's dictionary of modern English usage</title>
          <contributor><role type="author"/><person><name><surname>Fowler</surname><forename>H. W.</forename></name></person></contributor>
          <edition>4</edition>
          <series><title>Fowler dictionary series</title></series>
          <place><city>Oxford</city></place>
          <contributor><role type="publisher"/><organization><name>Oxford University Press</name></organization></contributor>
          <date type="published"><on>2015</on></date>
          <docidentifier type="ISBN">978-0-19-966135-0</docidentifier>
        </bibitem>
      XML
      string, result, rerendered = round_trip(model)
      expect(result.value(:creator)[:text]).to eq "FOWLER, H. W."
      expect(result.value(:edition)[:number]).to eq "4"
      expect(result.value(:series)[:title]).to eq "Fowler dictionary series"
      expect(result.value(:production)[:place]).to eq "Oxford"
      expect(result.value(:identifier)[:type]).to eq "ISBN"
      expect(result.residual).to be_empty
      expect(rerendered).to eq string
    end
  end

  it "returns text no element claims as residual, never dropping it" do
    r = parse("A title. _A title_. 2020. with unparsed trailing text",
              kind: "monograph")
    expect(r.residual).to eq "with unparsed trailing text"
  end
end
