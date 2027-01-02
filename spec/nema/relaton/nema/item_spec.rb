describe Relaton::Nema::Item do
  let(:yaml) do
    File.read "fixtures/data/nema-mg-10070-2026.yaml", encoding: "UTF-8"
  end
  let(:item) { described_class.from_yaml yaml }

  it "round-trips YAML" do
    expect(described_class.to_yaml(item)).to eq yaml
  end

  it "writes bibdata XML and reads it back" do
    xml = Relaton::Nema::Bibdata.to_xml(item)
    expect(Relaxng.new("../../grammar/biblio-compile.rng").validate(xml))
      .to eq []
    expect(Relaton::Nema::Item.from_xml(xml).docidentifier.first.content)
      .to eq "NEMA MG 10070-2026"
  end
end
