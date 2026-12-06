# frozen_string_literal: true

require_relative "../spec_helper"
require "relaton/bib"

# The clause 7 data elements the engine did not render (relaton#660),
# on the standard's own examples: creators' public identities (7.2),
# subsidiary creators (7.2), relationships (7.14) and rights metadata
# (7.15). A distributor, a surrogate and the type-specific elements have
# no data behind them in Relaton and stay unrendered.
RSpec.describe "ISO 690:2021 clause 7: creators' identities, subsidiary creators, relationships, rights" do
  def render(xml)
    Relaton::Render::Iso690::Renderer.render(
      Relaton::Bib::Item.from_xml(xml), style: "author-date",
    )
  end

  it "7.2 cites a creator's public identity after the name" do
    out = render(<<~XML)
      <bibitem type="book">
        <title>The unity of the organism</title>
        <contributor><role type="author"/><person><name><surname>Gordon</surname><forename>Dexter</forename></name><identifier type="ISNI">0000 0001 1948 6061</identifier></person></contributor>
        <date type="published"><on>2020</on></date>
      </bibitem>
    XML
    expect(out).to eq "GORDON, Dexter [ISNI 0000 0001 1948 6061]. _The unity of the organism_. 2020."
  end

  it "7.2 cites a subsidiary creator in the direct order with the role" do
    out = render(<<~XML)
      <bibitem type="book">
        <title>The Iliad of Homer</title>
        <contributor><role type="author"/><organization><name>Homer</name></organization></contributor>
        <contributor><role type="translator"/><person><name><surname>Pope</surname><forename>Alexander</forename></name></person></contributor>
        <contributor><role type="publisher"/><organization><name>Printed for J. Walker</name></organization></contributor>
        <place><city>London</city></place>
        <date type="published"><on>1813</on></date>
      </bibitem>
    XML
    expect(out).to eq "HOMER. _The Iliad of Homer_. Alexander POPE (translator). " \
                      "London: Printed for J. Walker, 1813."
  end

  it "7.14 cites a relationship as a labelled embedded reference" do
    out = render(<<~XML)
      <bibitem type="book">
        <title>Commentaries on Laozi</title>
        <contributor><role type="author"/><person><name><completename>WANG Bi</completename></name></person></contributor>
        <relation type="commentaryOn">
          <description>Commentary on</description>
          <bibitem type="book">
            <title>Tao Te Ching</title>
            <contributor><role type="author"/><organization><name>Laozi</name></organization></contributor>
          </bibitem>
        </relation>
      </bibitem>
    XML
    expect(out).to eq "WANG Bi. _Commentaries on Laozi_. Commentary on: LAOZI. _Tao Te Ching_."
  end

  it "7.14 names a translation's source and an inclusion by their labels" do
    out = render(<<~XML)
      <bibitem type="book">
        <title>Mario the magician and other stories</title>
        <contributor><role type="author"/><person><name><surname>Mann</surname><forename>Thomas</forename></name></person></contributor>
        <relation type="translatedFrom">
          <bibitem type="book"><title>Mario und der Zauberer</title>
            <contributor><role type="author"/><person><name><surname>Mann</surname><forename>Thomas</forename></name></person></contributor>
          </bibitem>
        </relation>
        <relation type="includedIn">
          <bibitem type="book"><title>Collected stories</title></bibitem>
        </relation>
      </bibitem>
    XML
    expect(out).to eq "MANN, Thomas. _Mario the magician and other stories_. " \
                      "Translated from: MANN, Thomas. _Mario und der Zauberer_. " \
                      "In: _Collected stories_."
  end

  it "7.15 cites the copyright date and owner, then the licence" do
    out = render(<<~XML)
      <bibitem type="book">
        <title>Words Without Borders</title>
        <date type="published"><on>2005</on></date>
        <copyright><from>2005</from><owner><organization><name>PEN American Center</name></organization></owner></copyright>
        <license>CC BY 4.0</license>
      </bibitem>
    XML
    expect(out).to eq "_Words Without Borders_. 2005. © 2005 PEN American Center. " \
                      "License: CC BY 4.0."
  end

  it "7.9's composer is the creator of music" do
    out = render(<<~XML)
      <bibitem type="music">
        <title>Violin concerto in D minor, Op. 47</title>
        <contributor><role type="composer"/><person><name><surname>Sibelius</surname><forename>Jean</forename></name></person></contributor>
      </bibitem>
    XML
    expect(out).to eq "SIBELIUS, Jean. _Violin concerto in D minor, Op. 47_."
  end

  describe "read back" do
    it "recognises the rights line and the relationships of a rendered reference" do
      model = Relaton::Bib::Item.from_xml(<<~XML)
        <bibitem type="book">
          <title>Mario the magician and other stories</title>
          <contributor><role type="author"/><person><name><surname>Mann</surname><forename>Thomas</forename></name></person></contributor>
          <date type="published"><on>2005</on></date>
          <copyright><from>2005</from><owner><organization><name>PEN American Center</name></organization></owner></copyright>
          <license>CC BY 4.0</license>
          <relation type="translatedFrom">
            <bibitem type="book"><title>Mario und der Zauberer</title>
              <contributor><role type="author"/><person><name><surname>Mann</surname><forename>Thomas</forename></name></person></contributor>
            </bibitem>
          </relation>
        </bibitem>
      XML
      string = Relaton::Render::Iso690::Renderer.render(model, style: "author-date")
      parsed = Relaton::Render::Iso690::Parser.parse(string, kind: "monograph")
      expect(parsed.value(:rights)).to include(year: "2005", owner: "PEN American Center",
                                                 license: "CC BY 4.0")
      expect(parsed.value(:relation)[:relations])
        .to eq ["Translated from: MANN, Thomas. _Mario und der Zauberer_"]
      expect(parsed.residual).to be_empty
    end
  end
end
