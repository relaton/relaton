describe Relaton::Bib::Contributor::Role do
  it "accepts reader as a contributor role" do
    expect(described_class.new(type: "reader").type).to eq("reader")
    expect(described_class.from_xml('<role type="reader"/>').type)
      .to eq("reader")
  end

  it "keeps reazer, which records in the wild carry" do
    role = described_class.from_xml('<role type="reazer"/>')
    expect(role.type).to eq("reazer")
    expect(role.to_xml).to include('type="reazer"')
  end
end
