# frozen_string_literal: true

require "tmpdir"
require "fileutils"

RSpec.describe Relaton::VProfile::Site do
  let(:index) { File.join(out, "index.html") }

  let(:root) { Dir.mktmpdir }
  let(:out) { Dir.mktmpdir }

  let(:org_context) do
    "https://vprofile.org/jsonld/profile/organization"
  end

  let(:body_doc) do
    <<~JSON
      {
        "@context": "#{org_context}",
        "@id": "https://relaton.org/orgs/example",
        "information": [
          {"@type": "OrganizationalInformation", "name": "The Example Body",
           "validity": {"@type": "Validity", "validFrom": "1947-02-23"}}
        ]
      }
    JSON
  end

  let(:committee_doc) do
    <<~JSON
      {
        "@context": "#{org_context}",
        "@id": "https://relaton.org/units/example/tc1",
        "parentOrganization": ["https://relaton.org/orgs/example"],
        "information": [
          {"@type": "OrganizationalInformation", "name": "TC 1",
           "validity": {"@type": "Validity", "validFrom": "1947-02-23"}}
        ],
        "relaton:kind": {"@type": "Kind", "concept": "technical committee",
                         "shared": "technical-committee"}
      }
    JSON
  end

  let(:group_doc) do
    <<~JSON
      {
        "@context": "#{org_context}",
        "@id": "https://relaton.org/units/example/tc1/wg1",
        "parentOrganization": ["https://relaton.org/units/example/tc1"],
        "information": [
          {"@type": "OrganizationalInformation", "name": "WG 1",
           "validity": {"@type": "Validity", "validFrom": "1947-02-23"}}
        ],
        "relaton:status": [
          {"@type": "Status", "value": "concluded",
           "validity": {"@type": "Validity", "validFrom": "2020-01-01"},
           "certainty": "inferred"}
        ]
      }
    JSON
  end

  let(:person_docs) do
    person = <<~JSON
      {
        "@context": "https://vprofile.org/jsonld/profile/personalProfile",
        "@id": "https://relaton.org/persons/example/jane-doe",
        "affiliations": ["https://relaton.org/persons/example/jane-doe/affiliation/tc1"]
      }
    JSON
    name = <<~JSON
      {
        "@context": "https://vprofile.org/jsonld/profile/personalName",
        "@id": "https://relaton.org/persons/example/jane-doe/name",
        "completeName": "Jane Doe"
      }
    JSON
    affiliation = <<~JSON
      {
        "@context": "https://vprofile.org/jsonld/profile/affiliation",
        "@id": "https://relaton.org/persons/example/jane-doe/affiliation/tc1",
        "roles": ["https://relaton.org/persons/example/jane-doe/affiliation/tc1/chair"]
      }
    JSON
    role = <<~JSON
      {
        "@context": "https://vprofile.org/jsonld/profile/affiliationRole",
        "@id": "https://relaton.org/persons/example/jane-doe/affiliation/tc1/chair",
        "title": "Chair",
        "organizations": ["https://relaton.org/units/example/tc1"],
        "validity": {"@type": "Validity", "validFrom": "2021-01-01"}
      }
    JSON
    { "persons/example/jane-doe.jsonld" => person,
      "persons/example/jane-doe/name.jsonld" => name,
      "persons/example/jane-doe/affiliation/tc1.jsonld" => affiliation,
      "persons/example/jane-doe/affiliation/tc1/chair.jsonld" => role }
  end

  def write(path, content)
    full = File.join(root, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end

  before do
    write("example/main.jsonld", body_doc)
    write("example/tc1.jsonld", committee_doc)
    write("example/tc1/wg1.jsonld", group_doc)
    person_docs.each { |path, content| write(path, content) }
    described_class.render(root, out)
  end

  after do
    FileUtils.remove_entry(root)
    FileUtils.remove_entry(out)
  end

  it "writes an index page and one page per body" do
    expect(index).to eq(File.join(out, "index.html"))
    expect(File.exist?(File.join(out, "example", "index.html"))).to be true
  end

  it "shows the structure of the body in the index" do
    expect(File.read(index)).to include("The Example Body")
      .and include("<td>2</td>")
      .and include("2 levels")
  end

  it "renders the units of a body as the tree their parents state" do
    page = File.read(File.join(out, "example", "index.html"))
    expect(page).to include("2 units, 2 levels deep")
      .and include("TC 1")
      .and include("WG 1")
      .and include("technical committee")
      .and include("concluded")
      .and include("inferred")
  end

  it "renders the persons of a body with their roles and units" do
    page = File.read(File.join(out, "example", "index.html"))
    expect(page).to include("Jane Doe")
      .and include("Chair")
      .and include("TC 1")
      .and include("2021-01-01")
  end

  it "renders the identifier of each unit as a dereferenceable link" do
    page = File.read(File.join(out, "example", "index.html"))
    expect(page).to include('href="https://relaton.org/units/example/tc1"')
  end

  it "writes the same site on a second run" do
    first = File.read(index)
    second_out = File.join(out, "second")
    described_class.render(root, second_out)
    expect(File.read(File.join(second_out, "index.html"))).to eq(first)
  end
end
