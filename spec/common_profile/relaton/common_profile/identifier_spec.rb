# frozen_string_literal: true

require "json"

RSpec.describe Relaton::CommonProfile::Identifier do
  it "carries the scheme, the notation and the canonical flag" do
    identifier = described_class.new(scheme: "iso-reference",
                                     notation: "ISO/TC 1", canonical: true)
    expect(identifier.to_hash).to eq(
      "@type" => "Identifier", "scheme" => "iso-reference",
      "notation" => "ISO/TC 1", "canonical" => true
    )
  end

  it "keeps a notation whole as the body writes it" do
    notation = "JTC 08 (D1/D2/D3/D4/D6/D8)"
    identifier = described_class.new(scheme: "iso-reference",
                                     notation: notation)
    read = described_class.from_json(identifier.to_json)
    expect(read.notation).to eq(notation)
    expect(read.canonical).to be_nil
  end

  it "states no member as required" do
    expect(described_class.new.validate).to be_empty
    expect(described_class.from_json("{}").to_hash)
      .to eq("@type" => "Identifier")
  end

  it "carries the canonical flag as a boolean, as the framework casts it" do
    expect(described_class.new(canonical: "true").canonical).to be(true)
    expect(described_class.new(canonical: false).canonical).to be(false)
    read = described_class.from_json({ "canonical" => false }.to_json)
    expect(read.canonical).to be(false)
  end

  it "reads a body's acronym scheme" do
    identifier = described_class.from_json(
      { "@type" => "Identifier", scheme: "ietf-acronym",
        notation: "quic" }.to_json,
    )
    expect(identifier.scheme).to eq("ietf-acronym")
    expect(identifier.notation).to eq("quic")
  end
end
