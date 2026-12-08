# frozen_string_literal: true

require "json"

# One relationship: the context, the identifier, the kind of the relation,
# the other person, the description and the validity. The kind states the
# relation of the other person to the subject.
RELATIONSHIP_DOCUMENT = <<~JSON
  {
    "@context": "https://vprofile.org/jsonld/profile/relationship",
    "@id": "https://directory.example.org/persons/jane.doe/relationship/john.doe",
    "kind": "colleague",
    "other": "https://directory.example.org/persons/john.doe",
    "description": "Co-editor of the metrology guide.",
    "validity": {"@type": "Validity", "validFrom": "2020-01-01"}
  }
JSON

RSpec.describe Relaton::VProfile::Relationship do
  let(:relationship) { described_class.from_json(RELATIONSHIP_DOCUMENT) }

  it "round-trips the document without loss" do
    expect(JSON.parse(relationship.to_json))
      .to eq(JSON.parse(RELATIONSHIP_DOCUMENT))
  end

  it "is byte-stable across a re-reading of its own output" do
    emitted = described_class.from_json(relationship.to_json).to_json
    expect(emitted).to eq(relationship.to_json)
  end

  it "states the context of the relationship" do
    doc = JSON.parse(relationship.to_json)
    expect(doc["@context"])
      .to eq("https://vprofile.org/jsonld/profile/relationship")
    expect(doc["@id"])
      .to eq("https://directory.example.org/persons/jane.doe/" \
             "relationship/john.doe")
  end

  it "carries the kind of the relation, as a value of the RelationshipType " \
     "enumeration" do
    expect(relationship.kind).to eq("colleague")
    %w[parent child sibling spouse partner relative guardian ward colleague
       manager subordinate assistant contact co-resident friend other]
      .each do |kind|
        expect(described_class.new(uid: "x", kind: kind, other: "y").validate)
          .to be_empty
      end
    expect(described_class.new(uid: "x", kind: "cousin", other: "y").validate)
      .not_to be_empty
  end

  it "names the other person by the identifier of the person that " \
     "represents that person" do
    expect(relationship.other)
      .to eq("https://directory.example.org/persons/john.doe")
  end

  it "carries the description and the validity of the relation" do
    expect(relationship.description.to_s)
      .to eq("Co-editor of the metrology guide.")
    expect(relationship.validity.valid_from).to eq("2020-01-01")
    expect(relationship.validity.valid_to).to be_nil
  end

  it "requires a uid, a kind and an other person" do
    expect(described_class.new.validate)
      .to include(an_instance_of(Lutaml::Model::RequiredAttributeMissingError))
    expect { described_class.new.validate! }
      .to raise_error(Lutaml::Model::ValidationError)
  end
end
