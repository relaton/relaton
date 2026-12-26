describe Relaton::Asme::Item do
  let(:yaml) { File.read "fixtures/data/asme-b18-3-2026.yaml", encoding: "UTF-8" }
  let(:item) { described_class.from_yaml yaml }

  it "round-trips YAML" do
    expect(described_class.to_yaml(item)).to eq yaml
  end

  it "writes bibdata XML and reads it back" do
    xml = Relaton::Asme::Bibdata.to_xml(item)
    expect(described_class.from_xml(xml).docidentifier.first.content)
      .to eq "ASME B18.3-2026"
  end
end
