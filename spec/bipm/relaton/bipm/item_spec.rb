describe Relaton::Bipm::Item do
  let(:input_yaml) { File.read "fixtures/item.yaml" }
  let(:item) { described_class.from_yaml input_yaml }

  it "round trip" do
    input_hash = YAML.safe_load input_yaml
    output_yaml = described_class.to_yaml item
    output_hash = YAML.safe_load output_yaml
    expect(output_hash).to eq input_hash
  end

  # relaton-bipm#49: `language` is a collection. YAML carries it as a list,
  # and XML as one element per value — which is the grammar's array form for
  # a repeatable element, not a single scalar.
  it "serializes language as an array" do
    expect(item.language).to eq %w[en fr]

    output_hash = YAML.safe_load described_class.to_yaml(item)
    expect(output_hash["language"]).to eq %w[en fr]

    xml = described_class.to_xml item
    expect(xml.scan(%r{<language>([^<]+)</language>}).flatten).to eq %w[en fr]
  end
end
