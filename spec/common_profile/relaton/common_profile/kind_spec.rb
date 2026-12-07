# frozen_string_literal: true

require "json"

RSpec.describe Relaton::CommonProfile::Kind do
  it "carries the body's term, the shared concept and how long it stands" do
    kind = described_class.new(concept: "Telecommunication Standardization " \
                                        "Advisory Group",
                               shared: "advisory-group",
                               duration: "standing",
                               scheme: "itu")
    expect(kind.to_hash).to eq(
      "@type" => "Kind",
      "concept" => "Telecommunication Standardization Advisory Group",
      "shared" => "advisory-group",
      "duration" => "standing",
      "scheme" => "itu",
    )
  end

  it "round-trips through the JSON-LD representation" do
    kind = described_class.new(concept: "Working Group",
                               shared: "working-group",
                               duration: "time-bound", scheme: "ietf")
    expect(described_class.from_json(kind.to_json).to_hash).to eq(kind.to_hash)
  end

  it "states no member as required" do
    expect(described_class.new.validate).to be_empty
    expect(described_class.from_json("{}").to_hash).to eq("@type" => "Kind")
  end

  it "carries a kind a body states no shared concept for" do
    kind = described_class.from_json(
      { "@type" => "Kind", concept: "Special Committee",
        scheme: "itu" }.to_json,
    )
    expect(kind.shared).to be_nil
    expect(kind.duration).to be_nil
  end
end
