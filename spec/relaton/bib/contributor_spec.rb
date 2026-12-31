require "relaton/bib"

# frozen_string_literal: true

describe Relaton::Bib::Contributor do
  # relaton/relaton#996: the BIPM brochure contributors carry the legacy
  # person shape (role + person); the contributor model must declare the
  # attribute itself and round-trip it without change.
  let(:person_xml) do
    '<contributor><role type="author"><description>author</description></role>' \
      '<person><name><completename>Alice Smith</completename></name></person></contributor>'
  end

  it "declares the person and organization attributes on the model" do
    expect(described_class.attributes.keys).to include(:person, :organization, :role)
  end

  it "reads a role + person contributor and writes the same shape back" do
    contributor = described_class.from_xml(person_xml)
    expect(contributor.person).to be_a(Relaton::Bib::Person)
    xml = contributor.to_xml
    expect(xml).to include("<person>")
    expect(xml).to include('<role type="author">')
    expect(xml).not_to include("<organization>")
    expect(described_class.from_xml(xml).person.name.completename.content).to eq("Alice Smith")
  end

  it "reads an organization contributor" do
    xml = '<contributor><organization><name>International Bureau of Weights and Measures</name></organization></contributor>'
    contributor = described_class.from_xml(xml)
    expect(contributor.organization).to be_a(Relaton::Bib::Organization)
    expect(contributor.to_xml).to include("<organization>")
    expect(contributor.to_xml).not_to include("<person>")
  end
end
