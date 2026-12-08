# frozen_string_literal: true

require "json"

# One affiliation display: the context, the identifier, the affiliation the
# display renders, and the organizations the rendering names, from the
# most specific to the most general. The second display of the profile's
# annex names the division and withholds the group.
AFFILIATION_DISPLAY_DOCUMENT = <<~JSON
  {
    "@context": "https://vprofile.org/jsonld/profile/affiliationDisplay",
    "@id": "https://directory.example.org/persons/jane.doe/display/division",
    "affiliation": "https://directory.example.org/persons/jane.doe/affiliation/institute",
    "organizations": [
      "https://directory.example.org/divisions/metrology",
      "https://directory.example.org"
    ]
  }
JSON

RSpec.describe Relaton::VProfile::AffiliationDisplay do
  let(:display) { described_class.from_json(AFFILIATION_DISPLAY_DOCUMENT) }

  it "round-trips the document without loss" do
    expect(JSON.parse(display.to_json))
      .to eq(JSON.parse(AFFILIATION_DISPLAY_DOCUMENT))
  end

  it "is byte-stable across a re-reading of its own output" do
    emitted = described_class.from_json(display.to_json).to_json
    expect(emitted).to eq(display.to_json)
  end

  it "states the context of the affiliation display" do
    doc = JSON.parse(display.to_json)
    expect(doc["@context"])
      .to eq("https://vprofile.org/jsonld/profile/affiliationDisplay")
    expect(doc["@id"])
      .to eq("https://directory.example.org/persons/jane.doe/" \
             "display/division")
  end

  it "names the affiliation the display is defined for" do
    expect(display.affiliation)
      .to eq("https://directory.example.org/persons/jane.doe/" \
             "affiliation/institute")
  end

  it "names the organizations the display renders, in their order" do
    expect(display.organizations).to eq([
                                          "https://directory.example.org/divisions/metrology",
                                          "https://directory.example.org",
                                        ])
  end

  it "requires a uid and an affiliation" do
    expect(described_class.new.validate)
      .to include(an_instance_of(Lutaml::Model::RequiredAttributeMissingError))
    expect { described_class.new.validate! }
      .to raise_error(Lutaml::Model::ValidationError)
  end
end
