# frozen_string_literal: true

# The subdivision of an organization, and the unit record it references
# (relaton/relaton#680): the reference is optional, so a subdivision that
# carries only a type and a name reads and writes as it always did.
RSpec.describe Relaton::Bib::Subdivision do
  let(:xml) do
    <<~XML
      <bibitem id="ISO1231994" type="standard" schema-version="v1.5.6">
        <formattedref>ISO 123:1994</formattedref>
        <title language="en">Screw threads</title>
        <docidentifier type="ISO">ISO 123:1994</docidentifier>
        <date type="published">
          <on>1994-01-01</on>
        </date>
        <contributor>
          <role type="author"/>
          <organization>
            <name>International Organization for Standardization</name>
            <subdivision type="technical-committee">
              <name>Screw threads</name>
              <unitRef scheme="iso-reference" notation="ISO/TC 1" at="2026-12-07"/>
            </subdivision>
            <abbreviation>ISO</abbreviation>
          </organization>
        </contributor>
      </bibitem>
    XML
  end

  let(:item) { Relaton::Bib::Bibitem.from_xml(xml) }
  let(:subdivision) { item.contributor.first.organization.subdivision.first }

  it "loads the unit reference of the subdivision" do
    reference = subdivision.unit_ref

    expect(reference).to be_a(Relaton::Org::Unit::UnitRef)
    expect(reference.scheme).to eq("iso-reference")
    expect(reference.notation).to eq("ISO/TC 1")
    expect(reference.at).to eq("2026-12-07")
  end

  it "validates the reference and the document" do
    expect(subdivision.validate).to eq([])
    expect(Relaxng.new("../../grammar/biblio-compile.rng")
      .validate(Relaton::Bib::Bibitem.to_xml(item))).to eq([])
  end

  it "serialises the document with the reference intact" do
    expect(Relaton::Bib::Bibitem.to_xml(item)).to be_xml_equivalent_to(xml)
  end

  it "rejects a reference whose date the record pattern cannot read" do
    subdivision.unit_ref.at = "7 December 2026"

    expect(subdivision.validate.map(&:to_s)).to include(/at/)
  end

  context "a subdivision that carries no reference" do
    let(:xml) do
      <<~XML
        <bibitem id="ISO1231994" type="standard" schema-version="v1.5.6">
          <formattedref>ISO 123:1994</formattedref>
          <title language="en">Screw threads</title>
          <docidentifier type="ISO">ISO 123:1994</docidentifier>
          <date type="published">
            <on>1994-01-01</on>
          </date>
          <contributor>
            <role type="author"/>
            <organization>
              <name>International Organization for Standardization</name>
              <subdivision type="technical-committee" subtype="Type">
                <name>Screw threads</name>
                <identifier>ISO/TC 1</identifier>
              </subdivision>
              <abbreviation>ISO</abbreviation>
            </organization>
          </contributor>
        </bibitem>
      XML
    end

    it "round-trips unchanged" do
      expect(subdivision.unit_ref).to be_nil
      expect(Relaton::Bib::Bibitem.to_xml(item)).to be_xml_equivalent_to(xml)
    end
  end

  # A metanorma presentation XML subdivision prints `<fmt-identifier>` beside
  # each `<identifier>` (relaton/relaton#1022). It is kept as the raw element
  # so the markup round-trips, and declaring the row keeps the XML plan lane
  # from falling back on an unknown child under lutaml 0.12.84's derived plans.
  context "a subdivision with a presentation fmt-identifier" do
    let(:xml) do
      <<~XML
        <bibitem id="ISO1231994" type="standard" schema-version="v1.5.6">
          <formattedref>ISO 123:1994</formattedref>
          <title language="en">Screw threads</title>
          <docidentifier type="ISO">ISO 123:1994</docidentifier>
          <date type="published">
            <on>1994-01-01</on>
          </date>
          <contributor>
            <role type="author"/>
            <organization>
              <name>International Organization for Standardization</name>
              <subdivision type="Technical committee" subtype="TC">
                <name>Food products</name>
                <identifier>TC 34</identifier>
                <fmt-identifier><tt><semx element="identifier">TC 34</semx></tt></fmt-identifier>
              </subdivision>
              <abbreviation>ISO</abbreviation>
            </organization>
          </contributor>
        </bibitem>
      XML
    end

    it "keeps the raw formatted identifier" do
      expect(subdivision.fmt_identifier).to eq([
        '<fmt-identifier><tt><semx element="identifier">TC 34</semx></tt></fmt-identifier>',
      ])
    end

    it "round-trips the presentation element" do
      expect(Relaton::Bib::Bibitem.to_xml(item)).to be_xml_equivalent_to(xml)
    end
  end
end
