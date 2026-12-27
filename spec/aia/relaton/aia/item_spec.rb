describe Relaton::Aia::Item do
  let(:yaml) { File.read "fixtures/data/nas1514-rev-3.yaml", encoding: "UTF-8" }
  let(:item) { described_class.from_yaml yaml }

  it "round-trips YAML" do
    expect(described_class.to_yaml(item)).to eq yaml
  end

  it "writes bibdata XML and reads it back" do
    xml = Relaton::Aia::Bibdata.to_xml(item)
    expect(described_class.from_xml(xml).docidentifier.first.content)
      .to eq "NAS1514 Rev 3"
  end
end
