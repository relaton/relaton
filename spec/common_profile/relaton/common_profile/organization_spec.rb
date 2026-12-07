# frozen_string_literal: true

require "json"

# One organization document in full, written in the member order clause 16
# of the Common Profile states: the context, the identifier, one
# information entry per period of the presentation with the present one
# first, the joint pair of parents ISO/IEC JTC 1 states, the means of
# contact at present, the memorable date of the foundation, and the
# register's extension members under their relaton: prefix.
CANONICAL = <<~JSON
  {
    "@context": "https://commonprofile.org/jsonld/profile/organization",
    "@id": "https://standards.example.org/directory/jtc1",
    "information": [
      {
        "@type": "OrganizationalInformation",
        "name": "ISO/IEC JTC 1",
        "legalName": "ISO/IEC Joint Technical Committee 1",
        "abbrevName": {"@value": "JTC 1", "@language": "en"},
        "description": "Information technology standards",
        "type": "standards-body",
        "logo": [
          {"@type": "Image", "uri": "https://standards.example.org/img/jtc1.svg",
           "mediaType": "image/svg+xml"}
        ],
        "location": {"@type": "GeographicLocation", "geo": "geo:46.2044,6.1432",
                     "timeZone": "Europe/Zurich"},
        "contacts": [
          {"@type": "Website", "uri": "https://jtc1.example.org"}
        ],
        "validity": {"@type": "Validity", "validFrom": "1987-11-01"}
      },
      {
        "@type": "OrganizationalInformation",
        "name": [
          {"@value": "ISO/IEC JTC 1/SC 27", "@language": "en"},
          {"@value": "ISO/CEI JTC 1/CEI/SC 27", "@language": "fr"}
        ],
        "contacts": [
          {"@type": "PhoneNumber", "country": "CH", "number": "tel:+41223412100"}
        ],
        "validity": {"@type": "Validity", "validFrom": "1961-01-01",
                     "validTo": "1987-10-31"}
      }
    ],
    "parentOrganization": [
      "https://standards.example.org/directory/iso",
      "https://standards.example.org/directory/iec"
    ],
    "contacts": [
      {"@type": "Website", "uri": "https://jtc1.example.org"},
      {"@type": "Email", "email": "mailto:jtc1@standards.example.org",
       "availability": [
         {"@type": "Availability", "availableDates": ["09:00:00/17:00:00"],
          "availableExclusions": ["2026-12-25"],
          "timeZone": "Europe/Zurich",
          "recurrence": "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR"}
       ]}
    ],
    "memorableDates": [
      {"@type": "MemorableDate", "date": "1987-11-01",
       "description": "Established jointly by ISO and IEC"}
    ],
    "relaton:identifiers": [
      {"@type": "Identifier", "scheme": "iso-reference",
       "notation": "ISO/IEC JTC 1", "canonical": true},
      {"@type": "Identifier", "scheme": "iso-id", "notation": "60676"}
    ],
    "relaton:kind": {"@type": "Kind", "concept": "Joint technical committee",
                     "shared": "joint-technical-committee",
                     "duration": "standing", "scheme": "iso"},
    "relaton:status": [
      {"@type": "Status", "value": "active", "certainty": "stated"}
    ],
    "relaton:dissolvedOn": "2026-12-31",
    "relaton:sources": [
      {"@type": "Source", "feed": "https://standards.example.org/feed.xml",
       "page": "jtc1", "at": "2026-12-07T00:00:00Z",
       "sha256": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"}
    ]
  }
JSON

RSpec.describe Relaton::CommonProfile::Organization do
  let(:organization) { described_class.from_json(CANONICAL) }

  it "round-trips the document without loss" do
    emitted = organization.to_json
    expect(JSON.parse(emitted)).to eq(JSON.parse(CANONICAL))
  end

  it "is byte-stable across a re-reading of its own output" do
    emitted = described_class.from_json(organization.to_json).to_json
    expect(emitted).to eq(organization.to_json)
  end

  it "states the context and the identifier of the resource" do
    doc = JSON.parse(organization.to_json)
    expect(doc["@context"])
      .to eq("https://commonprofile.org/jsonld/profile/organization")
    expect(doc["@id"]).to eq("https://standards.example.org/directory/jtc1")
  end

  it "carries one information entry per period, the present one first" do
    expect(organization.information.length).to eq(2)
    present, former = organization.information
    expect(present.validity.valid_to).to be_nil
    expect(former.validity.valid_to).to eq("1987-10-31")
    expect(former.name.strings.map(&:value))
      .to eq(["ISO/IEC JTC 1/SC 27", "ISO/CEI JTC 1/CEI/SC 27"])
  end

  it "carries the contact kinds the document names" do
    expect(organization.contacts.map(&:class))
      .to eq([Relaton::CommonProfile::Website, Relaton::CommonProfile::Email])
    availability = organization.contacts.last.availability.first
    expect(availability.available_dates).to eq(["09:00:00/17:00:00"])
    expect(availability.recurrence).to eq("FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR")
  end

  it "carries the logo, the location and the memorable dates" do
    present = organization.information.first
    expect(present.logo.first.media_type).to eq("image/svg+xml")
    expect(present.location.time_zone).to eq("Europe/Zurich")
    expect(organization.memorable_dates.first.date).to eq("1987-11-01")
  end

  it "carries the register's extension members" do
    doc = JSON.parse(organization.to_json)
    expect(organization.status.first.value).to eq("active")
    expect(organization.status.first.certainty).to eq("stated")
    expect(organization.dissolved_on).to eq("2026-12-31")
    expect(organization.sources.first.sha256)
      .to eq("e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    expect(doc.keys).to include("relaton:status", "relaton:dissolvedOn",
                                "relaton:sources")
  end

  it "carries the identifiers the body gives the organization" do
    doc = JSON.parse(organization.to_json)
    expect(organization.identifiers.map(&:class))
      .to eq([Relaton::CommonProfile::Identifier] * 2)
    canonical, other = organization.identifiers
    expect(canonical.scheme).to eq("iso-reference")
    expect(canonical.notation).to eq("ISO/IEC JTC 1")
    expect(canonical.canonical).to be(true)
    expect(other.canonical).to be_nil
    expect(doc["relaton:identifiers"].first)
      .to include("scheme" => "iso-reference", "canonical" => true)
  end

  it "carries what the organization is in its body's own words" do
    doc = JSON.parse(organization.to_json)
    expect(organization.kind).to be_a(Relaton::CommonProfile::Kind)
    expect(organization.kind.concept).to eq("Joint technical committee")
    expect(organization.kind.shared).to eq("joint-technical-committee")
    expect(organization.kind.duration).to eq("standing")
    expect(organization.kind.scheme).to eq("iso")
    expect(doc["relaton:kind"]).to include("@type" => "Kind",
                                           "shared" =>
                                             "joint-technical-committee")
  end

  it "states neither identifiers nor a kind where a document carries none" do
    bare = described_class.new(uid: "https://relaton.org/orgs/iso")
    expect(JSON.parse(bare.to_json).keys)
      .not_to include("relaton:identifiers", "relaton:kind")
  end

  it "requires a uid" do
    bare = described_class.new
    errors = bare.validate
    expect(errors).to include(an_instance_of(
                                Lutaml::Model::RequiredAttributeMissingError,
                              ))
    expect { bare.validate! }
      .to raise_error(Lutaml::Model::ValidationError)
  end

  it "validates a document that carries every required member" do
    expect(organization.validate).to be_empty
  end
end
