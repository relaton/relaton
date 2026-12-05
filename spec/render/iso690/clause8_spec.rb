# frozen_string_literal: true

require_relative "../spec_helper"
require "relaton/bib"

# ISO 690:2021 clause 8 through the default pack: each resource kind's
# elements in its table's order, and an absent element leaving nothing
# behind — no separator, no doubled punctuation, no orphaned space.
RSpec.describe "ISO 690:2021 clause 8 through the default pack" do
  def render(xml, style: "author-date")
    model = Relaton::Bib::Item.from_xml(xml)
    Relaton::Render::Iso690::Renderer.render(model, style: style)
  end

  describe "8.11.1 standards" do
    it "renders a draft's status bare after the title" do
      out = render(<<~XML)
        <bibitem type="standard">
          <title>Intellectual Property Rights in IETF Technology</title>
          <docidentifier type="IETF">RFC 3979</docidentifier>
          <contributor><role type="author"/><organization><name>Internet Engineering Task Force</name><abbreviation>IETF</abbreviation></organization></contributor>
          <status><stage>Best Current Practice</stage></status>
          <date type="published"><on>2005</on></date>
        </bibitem>
      XML
      expect(out).to eq(
        "INTERNET ENGINEERING TASK FORCE (IETF). " \
        "_RFC 3979 Intellectual Property Rights in IETF Technology_. " \
        "Best Current Practice. 2005.",
      )
    end

    it "does not cite a numeric stage code as a status" do
      out = render(<<~XML)
        <bibitem type="standard">
          <title>A title</title>
          <docidentifier type="ISO">ISO 1:2020</docidentifier>
          <status><stage>95</stage></status>
          <date type="published"><on>2020</on></date>
        </bibitem>
      XML
      expect(out).to eq "_ISO 1:2020 A title_. 2020."
    end

    it "keeps the designation when the model carries no title" do
      out = render(<<~XML)
        <bibitem type="standard"><docidentifier type="ISO">ISO 1</docidentifier></bibitem>
      XML
      expect(out).to eq "_ISO 1_."
    end

    it "renders an edition as an edition, not a version" do
      out = render(<<~XML)
        <bibitem type="standard">
          <docidentifier type="ISO">ISO 1</docidentifier>
          <edition>4</edition>
        </bibitem>
      XML
      expect(out).to eq "_ISO 1_. 4th ed."
    end
  end

  describe "7.9 numeration and pagination" do
    it "renders volume, issue and the page range in the resource's terms" do
      out = render(<<~XML)
        <bibitem type="techreport">
          <title>A report</title>
          <date type="published"><on>2020</on></date>
          <extent>
            <locality type="volume"><referenceFrom>6</referenceFrom></locality>
            <locality type="issue"><referenceFrom>3</referenceFrom></locality>
            <locality type="page"><referenceFrom>25</referenceFrom><referenceTo>45</referenceTo></locality>
          </extent>
        </bibitem>
      XML
      expect(out).to eq "_A report_. 2020. vol. 6, no. 3, pp. 25–45."
    end

    it "renders a page range alone" do
      out = render(<<~XML)
        <bibitem type="techreport">
          <title>A report</title>
          <extent><locality type="page"><referenceFrom>158</referenceFrom><referenceTo>159</referenceTo></locality></extent>
        </bibitem>
      XML
      expect(out).to eq "_A report_. pp. 158–159."
    end
  end

  describe "8.3 a component part of a monograph" do
    # The host's creator comes between "In:" and the host title, in the
    # style's name form with its editor marker
    it "renders the host's creator after In:, then the host title and the " \
       "table's order" do
      out = render(<<~XML)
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
      expect(out).to eq(
        "JUTURU, Vijaya. _Type 2 Diabetes_. In: KELLER, Kathleen (ed.). " \
        "_Encyclopedia of Obesity_. Sage Publications, 2008. " \
        "vol. 2, pp. 158–159. ISBN 978-1412952385.",
      )
    end

    it "renders a host without creators as the host title alone" do
      out = render(<<~XML)
        <bibitem type="inbook">
          <title>A part</title>
          <relation type="includedIn"><bibitem><title>A book</title></bibitem></relation>
        </bibitem>
      XML
      expect(out).to eq "_A part_. In: _A book_."
    end

    it "takes the edition, series and production from the host when the " \
       "part carries none" do
      out = render(<<~XML)
        <bibitem type="inbook">
          <title>A part</title>
          <relation type="includedIn">
            <bibitem>
              <title>A book</title>
              <edition>3</edition>
              <series><title>Studies</title><number>4</number></series>
              <contributor><role type="publisher"/><organization><name>Host Press</name></organization></contributor>
              <date type="published"><on>2001</on></date>
            </bibitem>
          </relation>
        </bibitem>
      XML
      expect(out).to eq "_A part_. In: _A book_. 3rd ed. _Studies_, no. 4. " \
                        "Host Press, 2001."
    end
  end

  describe "8.4 a component part within a serial" do
    # The 8.4 table has no "In:" row: the host serial's title follows
    # the part's title directly
    it "renders the host serial, then the numeration and pages after the date" do
      out = render(<<~XML)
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
      expect(out).to eq "_A part_. _Journal of Tests_. 2020. vol. 12, no. 3, pp. 45–52."
    end
  end

  describe "8.14 a web page" do
    it "renders the date of revision in brackets and the date of citation" do
      out = render(<<~XML)
        <bibitem type="webpage">
          <title>A page</title>
          <date type="published"><on>2020</on></date>
          <date type="updated"><on>2021-06</on></date>
          <date type="accessed"><on>2022-09-03</on></date>
          <uri type="src">https://example.org/page</uri>
        </bibitem>
      XML
      expect(out).to eq(
        "_A page_. 2020. [2021-06]. " \
        "Available from: https://example.org/page. [viewed: September 3, 2022].",
      )
    end

    it "names the web site after In:" do
      out = render(<<~XML)
        <bibitem type="webpage">
          <title>On the threshold of a brave new world</title>
          <contributor><role type="author"/><person><name><surname>Clark</surname><forename>Carol</forename></name></person></contributor>
          <relation type="includedIn"><bibitem><title>Blueprint of the body</title></bibitem></relation>
          <date type="published"><on>2000</on></date>
        </bibitem>
      XML
      expect(out).to eq "CLARK, Carol. _On the threshold of a brave new world_. " \
                        "In: _Blueprint of the body_. 2000."
    end
  end

  describe "an absent data element" do
    it "leaves nothing behind: no leading separator, no doubled punctuation, " \
       "no doubled space, one final period" do
      outputs = [
        render(<<~XML),
          <bibitem type="standard"><title>A title</title></bibitem>
        XML
        render(<<~XML),
          <bibitem type="standard"><docidentifier type="ISO">ISO 1</docidentifier></bibitem>
        XML
        render(<<~XML),
          <bibitem type="standard"><contributor><role type="author"/><organization><name>Org</name></organization></contributor></bibitem>
        XML
        render(<<~XML),
          <bibitem type="standard"><title>A title</title><contributor><role type="publisher"/><organization><name>Pub</name></organization></contributor></bibitem>
        XML
        render(<<~XML),
          <bibitem type="standard"><title>A title</title><date type="published"><on>2020</on></date></bibitem>
        XML
        render(<<~XML),
          <bibitem type="inbook"><title>A part</title></bibitem>
        XML
        render(<<~XML),
          <bibitem type="inbook"><title>A part</title><extent><locality type="page"><referenceFrom>7</referenceFrom></locality></extent></bibitem>
        XML
      ]
      outputs.each do |out|
        expect(out).to match(/\A[A-Z_\[]/)
        expect(out).to match(/\.\z/)
        expect(out).not_to match(/[.,;:]\s*[.,;:]/)
        expect(out).not_to match(/ {2}/)
        expect(out).not_to match(/\s\.\z/)
      end
      expect(outputs[0]).to eq "_A title_."
      expect(outputs[2]).to eq "ORG."
      expect(outputs[3]).to eq "_A title_. Pub."
      expect(outputs[6]).to eq "_A part_. p. 7."
    end
  end
end
