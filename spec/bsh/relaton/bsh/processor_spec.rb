# frozen_string_literal: true

RSpec.describe Relaton::Bsh::Processor do
  subject(:processor) { described_class.new }

  it "has the expected attributes" do
    expect(processor.short).to eq :relaton_bsh
    expect(processor.prefix).to eq "BSH"
    expect(processor.idtype).to eq "BSH"
    expect(processor.defaultprefix).to eq %r{^BSH\s}
    expect(processor.prefixes).to eq ["BSH"]
    expect(processor.pubid_class).to eq Pubid::Bsh::Identifier
  end

  it "matches the BSH prefix only" do
    expect(processor.defaultprefix.match?("BSH 20061")).to be_truthy
    expect(processor.defaultprefix.match?("ISO 9001")).to be_falsey
  end

  it "parses YAML into the BSH item model" do
    yaml = {
      "id" => "BSH 5000",
      "title" => [{ "language" => "de", "content" => "Handbuch Nautischer Funkdienst" }],
      "docidentifier" => [{ "content" => "BSH 5000", "type" => "BSH", "primary" => true }],
    }.to_yaml
    item = processor.from_yaml(yaml)
    expect(item).to be_a(Relaton::Bsh::ItemData)
    expect(item.docidentifier.first.content).to eq "BSH 5000"
  end

  it "has the shared grammar hash" do
    expect(processor.grammar_hash).to eq Relaton::Bsh.grammar_hash
  end
end
