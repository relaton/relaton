# frozen_string_literal: true

require "json"
require "tmpdir"

# The conversion of the file the SDOs publish: eleven vCards, one document
# each. The ISO card is the case the profile states in full -- a name in two
# languages, an abbreviation, a logo, four contacts and the interval the card
# dates them in.
SDO_VCF = "fixtures/input.vcf"

RSpec.describe Relaton::CommonProfile::Converters::FromVcf do
  around do |example|
    Dir.mktmpdir do |dir|
      @out = dir
      example.run
    end
  end

  let(:out) { @out }
  let(:report) { described_class.convert(SDO_VCF, out) }
  let(:document) do
    report
    JSON.parse(File.read(path_of("iso")))
  end

  def path_of(slug)
    File.join(out, slug, "main.jsonld")
  end

  it "writes one document per vCard, into the directory of its organization" do
    slugs = %w[3gpp astm calconnect cie etsi iec ieee iso itu-t oasis sae]
    expect(report.written.length).to eq(11)
    expect(report.written.map { |path| path.delete_prefix("#{out}/") }.sort)
      .to eq(slugs.sort.map { |slug| "#{slug}/main.jsonld" })
  end

  it "mints the identifier the organizational register refers to" do
    expect(document["@id"]).to eq("https://relaton.org/orgs/iso")
    itu = JSON.parse(File.read(path_of("itu-t")))
    expect(itu["@id"]).to eq("https://relaton.org/orgs/itu-t")
    expect(document["@context"]).to eq(Relaton::CommonProfile::Organization::CONTEXT)
  end

  it "states the names of the card in the languages they are written in" do
    information = document["information"].first
    expect(information["name"]).to eq(
      [{ "@value" => "International Organization for Standardization",
         "@language" => "en" },
       { "@value" => "Organisation internationale de normalisation",
         "@language" => "fr" }],
    )
    expect(information["abbrevName"]).to eq("ISO")
    expect(information["type"]).to eq("standards-body")
  end

  it "carries the logo, with no media type the card does not state" do
    logo = document["information"].first["logo"]
    expect(logo).to eq([{ "@type" => "Image",
                          "uri" => "https://www.iso.org/files/live/sites/" \
                                   "isoorg/files/store/en/PUB100360.png" }])
  end

  it "carries the contacts of the card in the order the card states them" do
    contacts = document["information"].first["contacts"]
    expect(contacts.map { |contact| contact["@type"] })
      .to eq(%w[LocatingAddress PhoneNumber Email Website])
    expect(contacts[0]).to eq(
      "@type" => "LocatingAddress",
      "profileId" => "https://www.rfc-editor.org/rfc/rfc6350#ADR",
      "address" => "Chemin de Blandonnet 8, CP 401, Vernier, Geneva, 1214, " \
                   "Switzerland",
    )
    expect(contacts[1]["number"]).to eq("tel:+41227490111")
    expect(contacts[2]["email"]).to eq("mailto:central@iso.org")
    expect(contacts[3]["uri"]).to eq("https://www.iso.org")
  end

  it "dates the information entry from DTSTART, and states no end for the " \
     "latest card of the organization, whose DTEND dates the snapshot" do
    expect(document["information"].first["validity"])
      .to eq("@type" => "Validity", "validFrom" => "2000-01-01")
  end

  it "states the provenance of the document from SOURCE and URL" do
    expect(document["relaton:sources"]).to eq(
      [{ "@type" => "Source", "feed" => "ISO Website",
         "page" => "https://www.iso.org" }],
    )
  end

  it "sets the fax numbers, the categories and the snapshot ends of the " \
     "latest cards aside, and defers nothing" do
    expect(report.set_aside).to eq(
      "fax numbers" => 3, "category lists" => 11,
      "snapshot ends of the latest cards" => 11
    )
    expect(report.deferred).to be_empty
    expect(report.to_s).to eq(
      "Wrote 11 organization documents\n" \
      "Set aside: fax numbers 3, category lists 11, " \
      "snapshot ends of the latest cards 11\n" \
      "Deferred nothing",
    )
  end

  it "writes a document the profile reads back without loss" do
    report
    written = File.read(path_of("iso"), encoding: "UTF-8")
    read = Relaton::CommonProfile::Organization.from_json(written)
    expect(read.validate).to be_empty
    expect(read.information.first.name.strings.map(&:language)).to eq(%w[en fr])
    expect(read.to_json(pretty: true)).to eq(written)
  end

  it "reads a tel URI as it is, and the media type of a logo" do
    source = File.join(out, "cards.vcf")
    File.write(source, <<~VCARD)
      BEGIN:VCARD
      VERSION:4.0
      FN:Acme
      ORG:ACME;Acme
      TEL;VALUE=uri:tel:+15551234
      LOGO;MEDIATYPE=image/png:https://acme.example.org/logo.png
      UID:acme-vcard-2000-2023
      END:VCARD
    VCARD
    acme = described_class.convert(source, File.join(out, "acme"))
    card = JSON.parse(File.read(File.join(out, "acme", "acme", "main.jsonld")))
    expect(card["@id"]).to eq("https://relaton.org/orgs/acme")
    expect(card["information"].first["contacts"]).to eq(
      [{ "@type" => "PhoneNumber", "number" => "tel:+15551234" }],
    )
    expect(card["information"].first["logo"].first["mediaType"])
      .to eq("image/png")
    expect(acme.set_aside).to be_empty
  end

  it "derives the slug of a card from ORG where the card states no UID" do
    source = File.join(out, "no-uid.vcf")
    File.write(source, <<~VCARD)
      BEGIN:VCARD
      VERSION:4.0
      FN:Acme
      ORG:ACME;Acme
      END:VCARD
    VCARD
    described_class.convert(source, File.join(out, "no-uid"))
    expect(File.exist?(File.join(out, "no-uid", "acme",
                                 "main.jsonld"))).to be(true)
  end

  it "leaves a card that states no identifier out, and reports it" do
    source = File.join(out, "no-identifier.vcf")
    File.write(source, "BEGIN:VCARD\nVERSION:4.0\nFN:Acme\nEND:VCARD\n")
    report = described_class.convert(source, File.join(out, "none"))
    expect(report.written).to be_empty
    expect(report.set_aside).to eq("cards stating no identifier" => 1)
  end

  it "writes one document with one information entry per card of an " \
     "organization, the latest period first and open-ended" do
    source = File.join(out, "eras.vcf")
    File.write(source, <<~VCARD)
      BEGIN:VCARD
      VERSION:4.0
      ORG:ACME;Acme
      UID:acme-vcard-2000-2010
      DTSTART:20000101T000000Z
      DTEND:20100601T000000Z
      END:VCARD
      BEGIN:VCARD
      VERSION:4.0
      ORG:ACME;Acme again
      UID:acme-vcard-2010-2023
      DTSTART:20100601T000000Z
      DTEND:20230515T103000Z
      END:VCARD
    VCARD
    report = described_class.convert(source, File.join(out, "eras"))
    expect(report.written.length).to eq(1)
    document = JSON.parse(File.read(report.written.first))
    expect(document["information"].map { |entry| entry["name"] })
      .to eq(["Acme again", "Acme"])
    expect(document["information"].map do |entry|
      entry["validity"].slice("validFrom", "validTo")
    end).to eq([{ "validFrom" => "2010-06-01" },
                { "validFrom" => "2000-01-01", "validTo" => "2010-06-01" }])
  end
end
