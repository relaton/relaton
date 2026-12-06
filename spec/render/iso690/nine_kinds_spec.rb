# frozen_string_literal: true

require_relative "../spec_helper"
require "tmpdir"
require "relaton/bib"

# ISO 690:2021 clause 8 gives nine further types of information resource
# their own tables (8.5–8.9, 8.12, 8.13, 8.15, 8.16). Each renders through
# the default pack in its table's order, on the standard's own examples.
RSpec.describe "ISO 690:2021 clause 8: programs, cartographic, audiovisual, graphic, music, archival, dataset, social, unpublished" do
  def render(xml, style: "author-date")
    Relaton::Render::Iso690::Renderer.render(
      Relaton::Bib::Item.from_xml(xml), style: style,
    )
  end

  it "8.5 a computer program: the version, the place and publisher, the date" do
    out = render(<<~XML)
      <bibitem type="software">
        <title>MySQL®</title>
        <contributor><role type="publisher"/><organization><name>Oracle Corp.</name></organization></contributor>
        <edition>Enterprise edition</edition>
        <place><city>Redwood City</city></place>
        <date type="published"><on>2015</on></date>
        <date type="accessed"><on>2016-03-23</on></date>
        <uri type="src">https://www.mysql.com</uri>
      </bibitem>
    XML
    expect(out).to eq "ORACLE CORP. _MySQL®_. Enterprise edition. " \
                      "Redwood City: Oracle Corp., 2015. " \
                      "Available from: https://www.mysql.com. [viewed: March 23, 2016]."
  end

  it "8.6 cartographic material: the series before the edition, the size after the date" do
    out = render(<<~XML)
      <bibitem type="map">
        <title>Administrative boundaries of Europe</title>
        <contributor><role type="publisher"/><organization><name>EuroGeographics</name></organization></contributor>
        <series><title>EuroGlobalMap</title><number>1:1 000 000</number></series>
        <edition>2</edition>
        <date type="published"><on>2021</on></date>
        <size><value>1 map : colour</value></size>
      </bibitem>
    XML
    expect(out).to eq "EUROGEOGRAPHICS. _Administrative boundaries of Europe_. " \
                      "_EuroGlobalMap_, no. 1:1 000 000. 2nd ed. EuroGeographics, 2021. " \
                      "1 map : colour."
  end

  it "8.7 audiovisual material" do
    out = render(<<~XML)
      <bibitem type="video">
        <title>Combining linear Support Vector Machines</title>
        <contributor><role type="author"/><person><name><surname>König</surname><forename>Rainer</forename></name></person></contributor>
        <series><title>Leipzig MMS Days</title></series>
        <date type="published"><on>2017</on></date>
        <uri type="src">https://doi.org/10.5446/30617</uri>
        <date type="accessed"><on>2019-04-14</on></date>
      </bibitem>
    XML
    expect(out).to eq "KÖNIG, Rainer. _Combining linear Support Vector Machines_. " \
                      "_Leipzig MMS Days_. 2017. " \
                      "Available from: https://doi.org/10.5446/30617. [viewed: April 14, 2019]."
  end

  it "8.8 art and graphic material, reached through a pack's types" do
    pack = File.join(Dir.mktmpdir, "graphic.yml")
    File.write(pack, <<~YML)
      name: graphic probe
      extends: author-date
      types:
        image: graphic
    YML
    out = render(<<~XML, style: pack)
      <bibitem type="image">
        <title>Judo fighters</title>
        <medium><genre>photograph</genre></medium>
        <contributor><role type="author"/><person><name><surname>Starkey</surname><forename>Hannah</forename></name></person></contributor>
        <relation type="includedIn"><bibitem><title>Moments in the modern world</title></bibitem></relation>
        <date type="published"><on>2000</on></date>
      </bibitem>
    XML
    expect(out).to eq "STARKEY, Hannah. _Judo fighters_ [photograph]. 2000. " \
                      "In: _Moments in the modern world_."
  end

  it "8.9 music" do
    out = render(<<~XML)
      <bibitem type="music">
        <title>Violin concerto in D minor, Op. 47</title>
        <contributor><role type="composer"/><person><name><surname>Sibelius</surname><forename>Jean</forename></name></person></contributor>
      </bibitem>
    XML
    # the composer is the creator of a musical work (8.9)
    expect(out).to eq "SIBELIUS, Jean. _Violin concerto in D minor, Op. 47_."
  end

  it "8.12 archival material" do
    out = render(<<~XML)
      <bibitem type="archival">
        <title>Meeting of Subcommittee on Mental Hygiene Personnel in School Programs. (1949, November 5–6)</title>
        <contributor><role type="author"/><organization><name>Subcommittee on Mental Hygiene Personnel in School Programs</name></organization></contributor>
        <medium><genre>archival document</genre></medium>
      </bibitem>
    XML
    expect(out).to eq "SUBCOMMITTEE ON MENTAL HYGIENE PERSONNEL IN SCHOOL PROGRAMS. " \
                      "_Meeting of Subcommittee on Mental Hygiene Personnel in School Programs. " \
                      "(1949, November 5–6)_ [archival document]."
  end

  it "8.13 a dataset: the host archive, the date, the file size last" do
    out = render(<<~XML)
      <bibitem type="dataset">
        <title>BigFoot NPP Surfaces for North and South American Sites, 2002–2004</title>
        <contributor><role type="author"/><person><name><surname>Turner</surname><forename>D.P.</forename></name></person></contributor>
        <medium><genre>dataset</genre></medium>
        <relation type="includedIn"><bibitem><title>Oak Ridge National Laboratory Distributed Active Archive Center</title></bibitem></relation>
        <date type="published"><on>2006</on></date>
        <docidentifier type="DOI">10.3334/ORNLDAAC/582</docidentifier>
        <size><value>52.6 MB</value></size>
      </bibitem>
    XML
    expect(out).to eq "TURNER, D.P. _BigFoot NPP Surfaces for North and South American Sites, " \
                      "2002–2004_. [dataset]. _Oak Ridge National Laboratory Distributed " \
                      "Active Archive Center_. 2006. https://doi.org/10.3334/ORNLDAAC/582. 52.6 MB."
  end

  it "8.15 a social media post: the service after the message" do
    out = render(<<~XML)
      <bibitem type="message">
        <title>Where Is Raed?</title>
        <contributor><role type="author"/><person><name><completename>Salam Pax</completename></name></person></contributor>
        <relation type="includedIn"><bibitem><title>Blogger</title></bibitem></relation>
        <medium><genre>blog</genre></medium>
        <date type="published"><on>2003-02-21</on></date>
        <uri type="src">http://dear_raed.blogspot.com</uri>
        <date type="accessed"><on>2018-08-06</on></date>
      </bibitem>
    XML
    expect(out).to eq "Salam Pax. _Where Is Raed?_. _Blogger_. [blog]. 2003. " \
                      "Available from: http://dear_raed.blogspot.com. [viewed: August 6, 2018]."
  end

  it "8.16 an unpublished work: the resource type after the title" do
    out = render(<<~XML)
      <bibitem type="unpublished">
        <title>Letter to Thomas Paine: Reason and Religion, from Philadelphia, 1786-07-03</title>
        <contributor><role type="author"/><person><name><surname>Franklin</surname><forename>Benjamin</forename></name></person></contributor>
        <medium><genre>letter</genre></medium>
        <date type="created"><on>1786-07-03</on></date>
      </bibitem>
    XML
    expect(out).to eq "FRANKLIN, Benjamin. _Letter to Thomas Paine: Reason and Religion, " \
                      "from Philadelphia, 1786-07-03_ [letter]. 1786."
  end

  it "an alert is an online resource" do
    out = render(<<~XML)
      <bibitem type="alert">
        <title>Tsunami warning</title>
        <date type="published"><on>2011</on></date>
      </bibitem>
    XML
    expect(out).to eq "_Tsunami warning_. 2011."
  end
end
