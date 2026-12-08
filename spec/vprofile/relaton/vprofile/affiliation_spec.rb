# frozen_string_literal: true

require "json"

# One affiliation and one of its roles, in the member order clause 16 of
# the vProfile states. The affiliation names the roles by their
# identifiers; the role carries the title, the department, the
# organizations in the order from the most specific to the most general,
# the validity, the memorable dates and the means of contact in the role.
AFFILIATION_DOCUMENT = <<~JSON
  {
    "@context": "https://vprofile.org/jsonld/profile/affiliation",
    "@id": "https://directory.example.org/persons/jane.doe/affiliation/institute",
    "kind": "employment",
    "description": "Employment",
    "roles": [
      "https://directory.example.org/persons/jane.doe/affiliation/institute/researcher",
      "https://directory.example.org/persons/jane.doe/affiliation/institute/chair-2"
    ],
    "relaton:sources": [
      {"@type": "Source", "feed": "register", "page": "institute",
       "at": "2026-12-07T00:00:00Z"}
    ]
  }
JSON

AFFILIATION_ROLE_DOCUMENT = <<~JSON
  {
    "@context": "https://vprofile.org/jsonld/profile/affiliationRole",
    "@id": "https://directory.example.org/persons/jane.doe/affiliation/institute/researcher",
    "title": "Research Scientist",
    "department": {"@value": "Division of Metrology", "@language": "en"},
    "organizations": [
      "https://directory.example.org/groups/metrology",
      "https://directory.example.org/divisions/metrology",
      "https://directory.example.org"
    ],
    "validity": {"@type": "Validity", "validFrom": "2015-03-01",
                 "validTo": "2021-02-28"},
    "memorableDates": [
      {"@type": "MemorableDate", "date": "2015-03-01",
       "description": "Appointed"}
    ],
    "contacts": [
      {"@type": "PhoneNumber", "country": "CH", "number": "tel:+41223412100"}
    ],
    "relaton:sources": [
      {"@type": "Source", "feed": "register", "page": "institute",
       "at": "2026-12-07T00:00:00Z"}
    ]
  }
JSON

RSpec.describe Relaton::VProfile::Affiliation do
  let(:affiliation) { described_class.from_json(AFFILIATION_DOCUMENT) }

  it "round-trips the document without loss" do
    expect(JSON.parse(affiliation.to_json))
      .to eq(JSON.parse(AFFILIATION_DOCUMENT))
  end

  it "states the context of the affiliation" do
    doc = JSON.parse(affiliation.to_json)
    expect(doc["@context"])
      .to eq("https://vprofile.org/jsonld/profile/affiliation")
    expect(doc["@id"])
      .to eq("https://directory.example.org/persons/jane.doe/" \
             "affiliation/institute")
  end

  it "carries the kind of the association, as a value of the " \
     "AffiliationKind enumeration" do
    expect(affiliation.kind).to eq("employment")
    expect(described_class.new(uid: "x", kind: "employment").validate)
      .to be_empty
    expect(described_class.new(uid: "x", kind: "partnership").validate)
      .not_to be_empty
  end

  it "carries the description of the association and the identifiers of " \
     "its roles" do
    expect(affiliation.description.to_s).to eq("Employment")
    expect(affiliation.roles.length).to eq(2)
    expect(affiliation.roles.first)
      .to eq("https://directory.example.org/persons/jane.doe/" \
             "affiliation/institute/researcher")
  end

  it "states an association the kind of which the directory does not " \
     "classify" do
    unclassified = described_class.new(
      uid: "https://relaton.org/persons/iho/x/affiliation/ibsc",
      sources: [Relaton::VProfile::Source.new(feed: "iho-web")],
    )
    expect(JSON.parse(unclassified.to_json).keys)
      .to eq(["@context", "@id", "relaton:sources"])
  end

  it "requires a uid" do
    expect(described_class.new.validate)
      .to include(an_instance_of(Lutaml::Model::RequiredAttributeMissingError))
  end
end

RSpec.describe Relaton::VProfile::AffiliationRole do
  let(:role) { described_class.from_json(AFFILIATION_ROLE_DOCUMENT) }

  it "round-trips the document without loss" do
    expect(JSON.parse(role.to_json))
      .to eq(JSON.parse(AFFILIATION_ROLE_DOCUMENT))
  end

  it "is byte-stable across a re-reading of its own output" do
    emitted = described_class.from_json(role.to_json).to_json
    expect(emitted).to eq(role.to_json)
  end

  it "states the context of the affiliation role" do
    doc = JSON.parse(role.to_json)
    expect(doc["@context"])
      .to eq("https://vprofile.org/jsonld/profile/affiliationRole")
  end

  it "carries the title of the position" do
    expect(role.title.to_s).to eq("Research Scientist")
  end

  it "carries the department in the language the record states" do
    expect(role.department.strings.first.value).to eq("Division of Metrology")
    expect(role.department.strings.first.language).to eq("en")
  end

  it "carries the organizations from the most specific to the most " \
     "general, each after the first the parent of the one before it" do
    expect(role.organizations).to eq([
                                       "https://directory.example.org/groups/metrology",
                                       "https://directory.example.org/divisions/metrology",
                                       "https://directory.example.org",
                                     ])
  end

  it "carries the period the role is held for" do
    expect(role.validity.valid_from).to eq("2015-03-01")
    expect(role.validity.valid_to).to eq("2021-02-28")
  end

  it "carries the memorable dates and the means of contact of the role" do
    expect(role.memorable_dates.first.description.to_s).to eq("Appointed")
    expect(role.contacts.map(&:class))
      .to eq([Relaton::VProfile::PhoneNumber])
  end

  it "carries the provenance of the register under its prefix" do
    expect(role.sources.first.page).to eq("institute")
  end

  it "requires a uid and a title" do
    errors = described_class.new.validate
    expect(errors.count do |e|
      e.is_a?(Lutaml::Model::RequiredAttributeMissingError)
    end)
      .to eq(2)
    expect { described_class.new.validate! }
      .to raise_error(Lutaml::Model::ValidationError)
  end
end
