describe Relaton::Ashrae::Item do
  let(:yaml) { File.read "fixtures/data/ashrae-standard-62-1-2022.yaml", encoding: "UTF-8" }
  let(:item) { described_class.from_yaml yaml }

  it "round-trips YAML" do
    expect(described_class.to_yaml(item)).to eq yaml
  end

  it "writes bibdata XML and reads it back" do
    xml = Relaton::Ashrae::Bibdata.to_xml(item)
    expect(described_class.from_xml(xml).docidentifier.first.content)
      .to eq "ASHRAE Standard 62.1-2022"
  end
end
