describe Relaton::Asme::Parser do
  let(:products) do
    JSON.parse(File.read("fixtures/catalogue/page-1.json"))["results"]
  end
  def parse(code, year)
    described_class.parse products.find { |p| p["ParentProductCode"] == code }, year
  end

  it "maps one edition of a catalogue product onto the flavor's model" do
    item = parse "B73.1", "2026"
    expect(item).to be_a Relaton::Asme::ItemData
    expect(item.docidentifier.map { |d| [d.type, d.content] })
      .to eq [["ASME", "ASME B73.1-2026"], ["ASME-PRODUCT", "J0192T"]]
    expect(item.docidentifier.first.primary).to be true
    expect(item.title.first.content)
      .to eq "Specification for Horizontal End Suction Centrifugal Pumps for Chemical Process"
    expect(item.edition.content).to eq "2026"
    expect(item.date.map { |d| [d.type, d.at.to_s] }).to eq [["published", "2026"]]
    expect(item.ext.doctype.content).to eq "standard"
    expect(item.ext.flavor).to eq "asme"
  end

  it "names the product page as the record's source" do
    expect(parse("B73.1", "2026").source.map { |u| [u.type, u.content] })
      .to eq [["src", "https://www.asme.org/codes-standards/find-codes-standards/" \
                      "b73-1-specification-horizontal-end-suction-centrifugal-pumps-chemical-process" \
                      "?productKey=J0192T"],
              ["product_id", "J0192T"]]
  end

  it "links an edition to the ones beside it in the chain" do
    expect(parse("B73.1", "2020").relation.map { |r| [r.type, r.bibitem.formattedref.content] })
      .to eq [["hasSuccessor", "ASME B73.1-2026"]]
    expect(parse("BPVC.II.D.C", "2023").relation.map(&:type))
      .to eq %w[hasSuccessor successorOf]
    expect(parse("B73.1", "2026").relation.map { |r| [r.type, r.bibitem.formattedref.content] })
      .to eq [["successorOf", "ASME B73.1-2020"]]
  end

  it "states a Spanish edition in the language the catalogue names" do
    item = parse "Y14.5_(SPANISH)", "2009"
    expect(item.language).to eq %w[es]
    expect(item.docidentifier.first.content).to eq "ASME Y14.5-2009 (SPANISH)"
  end

  it "defaults a product with no stated language to English" do
    expect(parse("A112.19.1_CSA_B45.2", "2024").language).to eq %w[en]
  end

  it "types a Boiler and Pressure Vessel Code section" do
    expect(parse("BPVC.II.D.C", "2025").ext.doctype.content)
      .to eq "boiler-and-pressure-vessel-code"
  end

  it "states the publisher with its abbreviation and URI, and the stage" do
    item = parse "B18.3", "2026"
    org = item.contributor.first.organization
    expect(item.contributor.first.role.first.type).to eq "publisher"
    expect(org.abbreviation.content).to eq "ASME"
    expect(org.identifier.map { |i| [i.type, i.content] })
      .to eq [["uri", "https://www.asme.org/"]]
    expect(item.status.stage.content).to eq "published"
    expect(item.script).to eq %w[Latn]
  end

  it "round-trips through YAML and XML" do
    item = parse "B18.3", "2026"
    expect(Relaton::Asme::Item.from_yaml(Relaton::Asme::Item.to_yaml(item))
      .docidentifier.first.content).to eq "ASME B18.3-2026"
    xml = Relaton::Asme::Bibdata.to_xml item
    expect(Relaton::Asme::Item.from_xml(xml).docidentifier.first.content)
      .to eq "ASME B18.3-2026"
  end
end
