# frozen_string_literal: true

require "json"

# One personal profile in full, written in the member order clause 16 of
# the vProfile states: the context, the identifier, the identifier of the
# personal name, the personal information without the name, the means of
# contact that hold irrespective of a position, the identifiers of the
# affiliation, relationship, qualification and publication resources, the
# keywords, the notes, the public keys, and the register's provenance
# under its relaton: prefix.
PERSON_DOCUMENT = <<~JSON
  {
    "@context": "https://vprofile.org/jsonld/profile/personalProfile",
    "@id": "https://directory.example.org/persons/jane.doe",
    "name": "https://directory.example.org/persons/jane.doe/name",
    "personalInformation": {
      "@type": "PersonalInformation",
      "gender": "female",
      "pronouns": ["she/her"],
      "biography": "Physicist and standards editor.",
      "spokenLanguages": [
        {"@type": "LocaleInfo", "language": "en"},
        {"@type": "LocaleInfo", "language": "fr", "script": "Latn",
         "transliteration": "iso24229-1"}
      ],
      "interests": [
        {"@type": "QuestionAndAnswer", "question": "Field",
         "answer": "Metrology"}
      ],
      "photos": [
        {"@type": "Image", "uri": "https://directory.example.org/img/jane.jpg",
         "mediaType": "image/jpeg"}
      ],
      "location": {"@type": "GeographicLocation", "geo": "geo:46.2044,6.1432",
                   "timeZone": "Europe/Zurich"},
      "memorableDates": [
        {"@type": "MemorableDate", "date": "--07-14",
         "description": "A memorable date of the person"}
      ]
    },
    "contacts": [
      {"@type": "Email", "email": "mailto:jane.doe@directory.example.org"}
    ],
    "affiliations": [
      "https://directory.example.org/persons/jane.doe/affiliation/institute"
    ],
    "relationships": [
      "https://directory.example.org/persons/jane.doe/relationship/john.doe"
    ],
    "qualifications": [
      "https://directory.example.org/persons/jane.doe/qualification/pmp"
    ],
    "publications": ["urn:isbn:978-1-111-11111-1"],
    "keywords": ["metrology"],
    "notes": ["Met at the assembly of 2026."],
    "publicKeys": [
      {"@type": "PublicKey",
       "uri": "https://directory.example.org/keys/jane.pem",
       "mediaType": "application/x-pem-file",
       "data": "MIIBIjANBgkqhkiG9w0BAQ", "kind": "signature"}
    ],
    "relaton:sources": [
      {"@type": "Source", "feed": "register", "page": "jane.doe",
       "at": "2026-12-07T00:00:00Z",
       "sha256": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"}
    ]
  }
JSON

RSpec.describe Relaton::VProfile::Person do
  let(:person) { described_class.from_json(PERSON_DOCUMENT) }

  it "round-trips the document without loss" do
    expect(JSON.parse(person.to_json)).to eq(JSON.parse(PERSON_DOCUMENT))
  end

  it "is byte-stable across a re-reading of its own output" do
    emitted = described_class.from_json(person.to_json).to_json
    expect(emitted).to eq(person.to_json)
  end

  it "states the context and the identifier of the resource" do
    doc = JSON.parse(person.to_json)
    expect(doc["@context"])
      .to eq("https://vprofile.org/jsonld/profile/personalProfile")
    expect(doc["@id"])
      .to eq("https://directory.example.org/persons/jane.doe")
  end

  it "names the personal name by its identifier, as a document of its own" do
    expect(person.name)
      .to eq("https://directory.example.org/persons/jane.doe/name")
  end

  it "carries the personal information as an embedded object that names " \
     "its class" do
    doc = JSON.parse(person.to_json)
    information = person.personal_information
    expect(information).to be_a(Relaton::VProfile::PersonalInformation)
    expect(doc["personalInformation"]["@type"])
      .to eq("PersonalInformation")
    expect(doc["personalInformation"]).not_to have_key("name")
    expect(doc["personalInformation"]).not_to have_key("validity")
  end

  it "carries the gender, the pronouns, the biography and the languages " \
     "the person speaks" do
    information = person.personal_information
    expect(information.gender).to eq("female")
    expect(information.pronouns.first.to_s).to eq("she/her")
    expect(information.biography.to_s).to eq("Physicist and standards editor.")
    plain, transliterated = information.spoken_languages
    expect(plain.language).to eq("en")
    expect(transliterated.language).to eq("fr")
    expect(transliterated.script).to eq("Latn")
    expect(transliterated.transliteration).to eq("iso24229-1")
  end

  it "carries the interests, the photographs, the location and the " \
     "memorable dates" do
    information = person.personal_information
    expect(information.interests.first.question).to eq("Field")
    expect(information.interests.first.answer).to eq("Metrology")
    expect(information.photos.first.media_type).to eq("image/jpeg")
    expect(information.location.time_zone).to eq("Europe/Zurich")
    expect(information.memorable_dates.first.date).to eq("--07-14")
  end

  it "carries the means of contact that hold irrespective of a position" do
    expect(person.contacts.map(&:class))
      .to eq([Relaton::VProfile::Email])
    expect(person.contacts.first.email)
      .to eq("mailto:jane.doe@directory.example.org")
  end

  it "names the resources of the person by their identifiers" do
    doc = JSON.parse(person.to_json)
    expect(doc["affiliations"])
      .to eq(["https://directory.example.org/persons/jane.doe/" \
              "affiliation/institute"])
    expect(doc["relationships"])
      .to eq(["https://directory.example.org/persons/jane.doe/" \
              "relationship/john.doe"])
    expect(doc["qualifications"])
      .to eq(["https://directory.example.org/persons/jane.doe/" \
              "qualification/pmp"])
    expect(doc["publications"]).to eq(["urn:isbn:978-1-111-11111-1"])
    expect(doc["keywords"]).to eq(["metrology"])
    expect(doc["notes"]).to eq(["Met at the assembly of 2026."])
  end

  it "carries the public keys of the person" do
    key = person.public_keys.first
    expect(key).to be_a(Relaton::VProfile::PublicKey)
    expect(key.uri)
      .to eq("https://directory.example.org/keys/jane.pem")
    expect(key.media_type).to eq("application/x-pem-file")
    expect(key.data).to eq("MIIBIjANBgkqhkiG9w0BAQ")
    expect(key.kind).to eq("signature")
  end

  it "carries the provenance of the register under its prefix" do
    doc = JSON.parse(person.to_json)
    expect(person.sources.first).to be_a(Relaton::VProfile::Source)
    expect(person.sources.first.sha256)
      .to eq("e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    expect(doc.keys).to include("relaton:sources")
  end

  it "states no member a person carries none of" do
    bare = described_class.new(uid: "https://directory.example.org/persons/x")
    expect(JSON.parse(bare.to_json).keys)
      .to eq(["@context", "@id"])
  end

  it "requires a uid" do
    bare = described_class.new
    expect(bare.validate)
      .to include(an_instance_of(Lutaml::Model::RequiredAttributeMissingError))
    expect { bare.validate! }
      .to raise_error(Lutaml::Model::ValidationError)
  end

  it "validates a document that carries every required member" do
    expect(person.validate).to be_empty
  end
end

RSpec.describe Relaton::VProfile::PersonalInformation do
  it "is an embedded object with no identity of its own" do
    information = described_class.new(
      gender: "other",
      pronouns: [{ "@value" => "il/elle", "@language" => "fr" }, "they/them"],
      location: Relaton::VProfile::GeographicLocation.new(
        geo: "geo:35.6812,139.7671", time_zone: "Asia/Tokyo",
      ),
    )
    doc = JSON.parse(information.to_json)
    expect(doc["@type"]).to eq("PersonalInformation")
    expect(doc["gender"]).to eq("other")
    expect(doc["pronouns"]).to eq([
                                    { "@value" => "il/elle",
                                      "@language" => "fr" }, "they/them"
                                  ])
    expect(doc["location"]).to include("geo" => "geo:35.6812,139.7671")
  end

  it "round-trips through the framework's own reading and writing" do
    information = described_class.new(
      spoken_languages: [Relaton::VProfile::LocaleInfo.new(language: "ja")],
    )
    read = described_class.from_json(information.to_json)
    expect(read.to_json).to eq(information.to_json)
  end

  it "rejects a gender the profile states no value for" do
    information = described_class.new(gender: "unknown")
    expect(information.validate).not_to be_empty
  end
end

RSpec.describe Relaton::VProfile::LocaleInfo do
  it "states the language the text is written in" do
    locale = described_class.new(language: "el", script: "Grek")
    expect(JSON.parse(locale.to_json))
      .to eq("@type" => "LocaleInfo", "language" => "el", "script" => "Grek")
  end

  it "requires a language" do
    expect(described_class.new.validate)
      .to include(an_instance_of(Lutaml::Model::RequiredAttributeMissingError))
  end
end

RSpec.describe Relaton::VProfile::QuestionAndAnswer do
  it "states the question that names the interest and the answer that " \
     "states it" do
    interest = described_class.new(question: "Field", answer: "Metrology")
    expect(JSON.parse(interest.to_json))
      .to eq("@type" => "QuestionAndAnswer", "question" => "Field",
             "answer" => "Metrology")
  end

  it "requires a question and an answer" do
    expect(described_class.new(question: "Field").validate)
      .to include(an_instance_of(Lutaml::Model::RequiredAttributeMissingError))
  end
end

RSpec.describe Relaton::VProfile::PublicKey do
  it "states the key the subject publishes" do
    key = described_class.new(uri: "https://directory.example.org/keys/x.pem",
                              kind: "encryption")
    expect(JSON.parse(key.to_json)).to eq(
      "@type" => "PublicKey",
      "uri" => "https://directory.example.org/keys/x.pem",
      "kind" => "encryption",
    )
  end

  it "is invalid where it states neither the URI nor the key itself" do
    expect(described_class.new(kind: "signature").validate).not_to be_empty
    expect(described_class.new(data: "MIIB").validate).to be_empty
  end
end
