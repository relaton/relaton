describe Relaton::Amca::Item do
  let(:yaml) { File.read "fixtures/data/ansi-amca-standard-208-18.yaml", encoding: "UTF-8" }
  let(:item) { described_class.from_yaml yaml }

  it "round-trips YAML" do
    expect(described_class.to_yaml(item)).to eq yaml
  end

  it "writes bibdata XML and reads it back" do
    xml = Relaton::Amca::Bibdata.to_xml(item)
    expect(described_class.from_xml(xml).docidentifier.first.content)
      .to eq "ANSI/AMCA Standard 208-18"
  end
end
