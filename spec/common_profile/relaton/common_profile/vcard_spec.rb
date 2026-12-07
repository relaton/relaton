# frozen_string_literal: true

# The reader against the file the SDOs publish (relaton/data-sdo-metadata):
# eleven vCard 4.0 records, one per body. The ISO card states its name in two
# languages and its address in seven components; the ITU-T card states its name
# in the six languages of the UN, three of them in a script of their own.
VCF = "fixtures/input.vcf"

RSpec.describe Relaton::CommonProfile::VCard do
  it "reads one record per vCard of a file" do
    expect(described_class.read(VCF).length).to eq(11)
  end

  it "reads the properties of a card in the order the card states them" do
    card = described_class.read(VCF).first
    expect(card.properties.map(&:name).first(6))
      .to eq(%w[VERSION FN ORG ADR TEL FAX])
  end

  it "answers a property by its name whatever the case the file writes" do
    card = described_class.read(VCF).first
    expect(card["fn"].components.length).to eq(2)
    expect(card.value("Uid")).to eq("iso-vcard-2000-2023")
  end

  it "splits the names of FN and of ORG into the components they state" do
    card = described_class.read(VCF).first
    expect(card["FN"].components)
      .to eq(["International Organization for Standardization",
              "Organisation internationale de normalisation"])
    expect(card["ORG"].components.first).to eq("ISO")
  end

  it "keeps a comma inside a component, which is not a separator" do
    card = described_class.read(VCF).find do |each|
      each.value("UID").include?("ieee")
    end
    expect(card["ORG"].components)
      .to eq(["IEEE",
              "Institute of Electrical and Electronics Engineers,Incorporated"])
  end

  it "splits an address into the seven components of its structure" do
    card = described_class.read(VCF).first
    expect(card["ADR"].components)
      .to eq(["Chemin de Blandonnet 8", "", "CP 401", "Vernier, Geneva", "",
              "1214", "Switzerland"])
  end

  it "reads the six names of the ITU-T card, in their own scripts" do
    card = described_class.read(VCF).find do |each|
      each.value("UID").include?("itu-t")
    end
    names = card["FN"].components
    expect(names.length).to eq(6)
    expect(names.first).to eq("International Telecommunication Union - " \
                              "Telecommunication Standardization Sector")
    expect(names).to include("联合国国际电信联盟电信标准化部门",
                             "الاتحاد الدولي للاتصالات - قطاع تقييس الاتصالات")
    expect(card["ORG"].components.first).to eq("ITU-T")
  end

  it "reads the dates and the provenance of a card" do
    card = described_class.read(VCF).first
    expect(card.value("DTSTART")).to eq("20000101T000000Z")
    expect(card.value("DTEND")).to eq("20230515T103000Z")
    expect(card.value("SOURCE")).to eq("ISO Website")
    expect(card["CATEGORIES"].components)
      .to eq(["Standards Body,International"])
  end

  it "reads every property of a name where a card states several" do
    text = "BEGIN:VCARD\nTEL:+1 2\nTEL:+3 4\nEND:VCARD\n"
    expect(described_class.parse(text).first.all("TEL").map(&:value))
      .to eq(["+1 2", "+3 4"])
  end

  it "unfolds a content line the file folds" do
    text = "BEGIN:VCARD\nFN:Inter\n national\nEND:VCARD\n"
    expect(described_class.parse(text).first["FN"].value).to eq("International")
  end

  it "reads the parameters of a property, with every value they state" do
    text = "BEGIN:VCARD\nTEL;TYPE=\"work,voice\";MEDIATYPE=x,y:+1 2\n" \
           "END:VCARD\n"
    phone = described_class.parse(text).first["TEL"]
    expect(phone.value).to eq("+1 2")
    expect(phone.params).to eq("TYPE" => %w[work voice], "MEDIATYPE" => %w[x y])
    expect(phone.param("MEDIATYPE")).to eq(%w[x y])
  end

  it "keeps a separator a value escapes inside its component" do
    text = "BEGIN:VCARD\nNOTE:a#{'\\'};b\nEND:VCARD\n"
    expect(described_class.parse(text).first["NOTE"].components).to eq(["a;b"])
  end

  it "reads the line endings a file may state" do
    text = "BEGIN:VCARD\r\nFN:Acme\r\nEND:VCARD\r\n"
    expect(described_class.parse(text).first["FN"].value).to eq("Acme")
  end

  it "reads no record out of a text that states no vCard" do
    expect(described_class.parse("")).to eq([])
    expect(described_class.parse("FN:Acme\n")).to eq([])
  end
end
