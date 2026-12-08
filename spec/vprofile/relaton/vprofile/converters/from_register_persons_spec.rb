# frozen_string_literal: true

require "json"
require "tmpdir"
require "relaton/org"

# The persons conversion of four records of the organizational register of
# relaton, as the register holds them: a commission whose members are
# organizations and whose chair and vice-chair are persons, a board with
# two vice-chairs and a post that states no role, a study group whose
# chair holds a post in a second group of the same body, and the second
# group.
REGISTER_PERSONS = "fixtures/register-persons"

# Every document the conversion of the fixture register writes, as the
# body and the key its path is at under the output directory
WRITTEN = [
  "iho/cdre-rod-nairn-iho.jsonld",
  "iho/cdre-rod-nairn-iho/affiliation/ibsc.jsonld",
  "iho/cdre-rod-nairn-iho/affiliation/ibsc/vice-chair.jsonld",
  "iho/cdre-rod-nairn-iho/name.jsonld",
  "iho/dr-anonymous.jsonld",
  "iho/dr-anonymous/affiliation/ibsc.jsonld",
  "iho/dr-anonymous/name.jsonld",
  "iho/ibsc.jsonld",
  "iho/main.jsonld",
  "iho/mr-sobri-syawie-fig.jsonld",
  "iho/mr-sobri-syawie-fig/affiliation/ibsc.jsonld",
  "iho/mr-sobri-syawie-fig/affiliation/ibsc/chair.jsonld",
  "iho/mr-sobri-syawie-fig/name.jsonld",
  "iho/mr-thomas-dehling-ger.jsonld",
  "iho/mr-thomas-dehling-ger/affiliation/nshc.jsonld",
  "iho/mr-thomas-dehling-ger/affiliation/nshc/vice-chair.jsonld",
  "iho/mr-thomas-dehling-ger/name.jsonld",
  "iho/nshc.jsonld",
  "iho/professor-emeritus-lysandros-tsoulos-ica.jsonld",
  "iho/professor-emeritus-lysandros-tsoulos-ica/affiliation/ibsc.jsonld",
  "iho/professor-emeritus-lysandros-tsoulos-ica/affiliation/ibsc/" \
  "vice-chair.jsonld",
  "iho/professor-emeritus-lysandros-tsoulos-ica/name.jsonld",
  "iho/radm-angus-essenhigh-uk.jsonld",
  "iho/radm-angus-essenhigh-uk/affiliation/nshc.jsonld",
  "iho/radm-angus-essenhigh-uk/affiliation/nshc/chair.jsonld",
  "iho/radm-angus-essenhigh-uk/name.jsonld",
  "itu-t/dettner-harald.jsonld",
  "itu-t/dettner-harald/affiliation/tsag.jsonld",
  "itu-t/dettner-harald/affiliation/tsag/vice-chair.jsonld",
  "itu-t/dettner-harald/name.jsonld",
  "itu-t/hayes-stephen.jsonld",
  "itu-t/hayes-stephen/affiliation/sg16.jsonld",
  "itu-t/hayes-stephen/affiliation/sg16/vice-chair.jsonld",
  "itu-t/hayes-stephen/affiliation/tsag.jsonld",
  "itu-t/hayes-stephen/affiliation/tsag/chair.jsonld",
  "itu-t/hayes-stephen/name.jsonld",
  "itu-t/main.jsonld",
  "itu-t/sg16.jsonld",
  "itu-t/tsag.jsonld",
].freeze

RSpec.describe Relaton::VProfile::Converters::FromRegisterPersons do
  around do |example|
    Dir.mktmpdir do |dir|
      @out = dir
      example.run
    end
  end

  let(:out) { @out }
  let(:report) { described_class.convert(REGISTER_PERSONS, out) }

  def document_of(body, key)
    report
    JSON.parse(File.read(File.join(out, body, "#{key}.jsonld")))
  end

  def convert_record(record, directory)
    dir = File.join(out, "register")
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "#{directory}.yaml"), record.to_yaml)
    described_class.convert(dir, File.join(out, "documents"))
  end

  it "writes one unit document, one person document and one personal " \
     "name document per distinct holder of a body, one affiliation " \
     "document per person and unit, and one role document per post" do
    written = report.written.map { |path| path.delete_prefix("#{out}/") }
    expect(written.sort).to eq(WRITTEN)
  end

  it "mints the identifier of a person from the body and the holder's " \
     "name, for the register states no identifier of any holder" do
    person = document_of("itu-t", "hayes-stephen")
    expect(person["@id"])
      .to eq("https://relaton.org/persons/itu-t/hayes-stephen")
    expect(person["@context"])
      .to eq("https://vprofile.org/jsonld/profile/personalProfile")
    expect(person["name"])
      .to eq("https://relaton.org/persons/itu-t/hayes-stephen/name")
  end

  it "names one person the holders whose names reduce alike, so a holder " \
     "who holds posts in two units of a body is one person of that body" do
    person = document_of("itu-t", "hayes-stephen")
    uid = "https://relaton.org/persons/itu-t/hayes-stephen"
    affiliations = ["#{uid}/affiliation/sg16", "#{uid}/affiliation/tsag"]
    expect(person["affiliations"].sort).to eq(affiliations)
  end

  it "states the holder's name as the complete name the register records, " \
     "and breaks no name into components" do
    name = document_of("iho", "radm-angus-essenhigh-uk/name")
    expect(name["@context"])
      .to eq("https://vprofile.org/jsonld/profile/personalName")
    expect(name["completeName"]).to eq("RAdm Angus Essenhigh (UK)")
    expect(name).not_to have_key("givenName")
    expect(name).not_to have_key("surname")
  end

  it "states the role the post is, over the term the post runs for, in " \
     "the unit the post is held in" do
    role = document_of("iho", "radm-angus-essenhigh-uk/affiliation/nshc/chair")
    expect(role["@context"])
      .to eq("https://vprofile.org/jsonld/profile/affiliationRole")
    expect(role["title"]).to eq("chair")
    expect(role["organizations"])
      .to eq(["https://relaton.org/units/iho/nshc"])
    expect(role["validity"]).to eq(
      "@type" => "Validity", "validFrom" => "2023", "validTo" => "2026",
    )
  end

  it "states no validity for a role whose term states no start, and " \
     "reports the interval" do
    role = document_of("itu-t", "dettner-harald/affiliation/tsag/vice-chair")
    expect(role).not_to have_key("validity")
    expect(report.set_aside["intervals stating no start"]).to eq(1)
  end

  it "numbers a role of an affiliation whose key is taken already" do
    source = File.join(REGISTER_PERSONS, "iho", "ibsc.yaml")
    record = Relaton::Org::Unit.from_yaml(File.read(source, encoding: "UTF-8"))
    holder = Relaton::Org::Unit::Agent.new(name: "Cdre. Rod NAIRN (IHO)")
    record.posts << Relaton::Org::Unit::Post.new(role: "vice-chair",
                                                 holder: holder)
    convert_record(record, "twice")
    path = %w[documents iho cdre-rod-nairn-iho affiliation ibsc.jsonld]
    roles = JSON.parse(File.read(File.join(out, *path)))["roles"]
    uid = "https://relaton.org/persons/iho/cdre-rod-nairn-iho/affiliation/ibsc"
    expect(roles).to eq(["#{uid}/vice-chair", "#{uid}/vice-chair-2"])
  end

  it "states the association of a person whose post states no role, and " \
     "reports the post" do
    affiliation = document_of("iho", "dr-anonymous/affiliation/ibsc")
    expect(affiliation["@context"])
      .to eq("https://vprofile.org/jsonld/profile/affiliation")
    expect(affiliation).not_to have_key("roles")
    expect(report.set_aside["posts stating no role"]).to eq(1)
  end

  it "carries the members, the secretariat and the liaisons of a record " \
     "the way the register records them, as relaton:-prefixed members of " \
     "the unit document" do
    unit = document_of("iho", "nshc")
    iho = { "@type" => "Agent", "ref" => "https://relaton.org/orgs/iho",
            "name" => "International Hydrographic Organization",
            "abbreviation" => "IHO" }
    belgium = { "@type" => "Membership",
                "member" => { "@type" => "Agent", "name" => "Belgium" },
                "role" => "member" }
    observer = { "@type" => "Membership", "member" => iho,
                 "role" => "observer" }
    expect(unit["relaton:members"]).to eq([belgium, observer])
    expect(unit["relaton:secretariats"])
      .to eq([{ "@type" => "Secretariat", "organization" => iho }])
    expect(unit["relaton:liaisons"]).to eq(
      [{ "@type" => "Liaison",
         "target" => { "@type" => "UnitRef", "scheme" => "organization",
                       "notation" => "FIG" },
         "type" => "joint" }],
    )
  end

  it "carries the charter of a record the way the register records it" do
    document = { "@type" => "DocumentRef",
                 "ref" => "https://iho.int/uploads/user/pubs/" \
                          "ibsc-charter.pdf",
                 "identifier" => "IBSC/1" }
    expect(document_of("iho", "ibsc")["relaton:charter"]).to eq(
      "@type" => "Charter", "document" => document,
      "validity" => { "@type" => "Validity", "validFrom" => "2018-09-01" }
    )
    expect(document_of("itu-t", "tsag")["relaton:charter"]).to eq(
      "@type" => "Charter",
      "document" => { "@type" => "DocumentRef",
                      "identifier" => "TSAG-D-01" },
    )
  end

  it "writes documents of every class the profile reads back without loss" do
    classes = {
      "personalProfile" => Relaton::VProfile::Person,
      "personalName" => Relaton::VProfile::PersonalName,
      "affiliation" => Relaton::VProfile::Affiliation,
      "affiliationRole" => Relaton::VProfile::AffiliationRole,
      "organization" => Relaton::VProfile::Organization,
    }
    report.written.each do |path|
      written = File.read(path, encoding: "UTF-8")
      name = JSON.parse(written)["@context"].rpartition("/").last
      read = classes.fetch(name).from_json(written)
      expect(read.validate).to be_empty
      expect(read.to_json(pretty: true)).to eq(written)
    end
  end

  it "refers from every document only to documents it writes" do
    report
    ids = report.written.to_h do |path|
      [JSON.parse(File.read(path))["@id"], path]
    end
    report.written.each do |path|
      doc = JSON.parse(File.read(path))
      refs = [doc["name"], doc["affiliation"], doc["affiliations"],
              doc["roles"]].flatten.compact
      refs.each { |ref| expect(ids).to include(ref) }
    end
  end

  it "writes the same documents the second run writes, identifier for " \
     "identifier" do
    report
    second = described_class.convert(REGISTER_PERSONS,
                                     File.join(out, "second"))
    read_ids = lambda do |rep|
      rep.written.map { |path| JSON.parse(File.read(path))["@id"] }.sort
    end
    expect(read_ids.call(second)).to eq(read_ids.call(report))
  end

  it "leaves a record whose holder states no key out, and reports it" do
    source = File.join(REGISTER_PERSONS, "itu-t", "tsag.yaml")
    record = Relaton::Org::Unit.from_yaml(File.read(source, encoding: "UTF-8"))
    holder = Relaton::Org::Unit::Agent.new(name: "--")
    record.posts << Relaton::Org::Unit::Post.new(role: "chair",
                                                 holder: holder)
    result = convert_record(record, "nameless")
    expect(result.set_aside["holder names that state no key"]).to eq(1)
    expect(File.exist?(File.join(out, "documents", "itu-t", "--.jsonld")))
      .to be(false)
  end

  it "counts what it set aside and what it deferred" do
    expect(report.set_aside).to eq(
      "sdo agents" => 3, "record bookkeeping" => 4,
      "posts stating no role" => 1, "intervals stating no start" => 1
    )
    expect(report.deferred).to be_empty
    expect(report.to_s).to eq(
      "Wrote 39 documents\n" \
      "Set aside: record bookkeeping 4, posts stating no role 1, " \
      "sdo agents 3, intervals stating no start 1\n" \
      "Deferred nothing",
    )
  end
end
