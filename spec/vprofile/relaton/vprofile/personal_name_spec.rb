# frozen_string_literal: true

require "json"

# One personal name in full: the context, the identifier, the honorifics,
# the given names, the surname, the generational portion, the preformatted
# form the structured name model names the complete name, and the
# register's provenance under its relaton: prefix. The personalName
# context binds no member names: its vocabulary is the vocabulary of the
# profile, which every member of the document resolves against.
PERSONAL_NAME_DOCUMENT = <<~JSON
  {
    "@context": "https://vprofile.org/jsonld/profile/personalName",
    "@id": "https://directory.example.org/persons/jane.doe/name",
    "honorific": ["Dr."],
    "givenName": ["Jane", "Q."],
    "surname": "Doe",
    "generationalName": "III",
    "completeName": "Dr. Jane Q. Doe III",
    "relaton:sources": [
      {"@type": "Source", "feed": "register", "page": "jane.doe",
       "at": "2026-12-07T00:00:00Z"}
    ]
  }
JSON

RSpec.describe Relaton::VProfile::PersonalName do
  let(:name) { described_class.from_json(PERSONAL_NAME_DOCUMENT) }

  it "round-trips the document without loss" do
    expect(JSON.parse(name.to_json)).to eq(JSON.parse(PERSONAL_NAME_DOCUMENT))
  end

  it "is byte-stable across a re-reading of its own output" do
    emitted = described_class.from_json(name.to_json).to_json
    expect(emitted).to eq(name.to_json)
  end

  it "states the context of the personal name" do
    doc = JSON.parse(name.to_json)
    expect(doc["@context"])
      .to eq("https://vprofile.org/jsonld/profile/personalName")
    expect(doc["@id"])
      .to eq("https://directory.example.org/persons/jane.doe/name")
  end

  it "carries the components of the name in the forms the profile writes " \
     "them with" do
    expect(name.honorific).to eq(["Dr."])
    expect(name.given_name).to eq(["Jane", "Q."])
    expect(name.surname).to eq("Doe")
    expect(name.generational_name).to eq("III")
  end

  it "carries the preformatted form the structured name model names the " \
     "complete name" do
    expect(name.complete_name).to eq("Dr. Jane Q. Doe III")
  end

  it "carries the provenance of the register under its prefix" do
    expect(name.sources.first.feed).to eq("register")
  end

  it "states a name the components of which are not known, as the " \
     "complete name alone" do
    complete = described_class.new(
      uid: "https://relaton.org/persons/iho/adam-greenland/name",
      complete_name: "Adam GREENLAND",
    )
    doc = JSON.parse(complete.to_json)
    expect(doc.keys)
      .to eq(["@context", "@id", "completeName"])
    expect(complete.validate).to be_empty
  end

  it "requires a uid" do
    expect(described_class.new.validate)
      .to include(an_instance_of(Lutaml::Model::RequiredAttributeMissingError))
  end
end
