# frozen_string_literal: true

RSpec.describe Relaton::CommonProfile::Converters::Report do
  it "counts what is set aside and what is deferred, by kind" do
    report = described_class.new
    report.set_aside!("fax numbers")
    report.set_aside!("fax numbers")
    report.set_aside!("category lists", 11)
    report.defer!("members", 3)
    expect(report.set_aside).to eq("fax numbers" => 2, "category lists" => 11)
    expect(report.deferred).to eq("members" => 3)
  end

  it "counts nothing where there is nothing to count" do
    report = described_class.new
    report.set_aside!("fax numbers", 0)
    report.defer!("members", 0)
    expect(report.set_aside).to be_empty
    expect(report.deferred).to be_empty
  end

  it "records the documents written" do
    report = described_class.new
    report.written!("out/iso/main.jsonld")
    expect(report.written).to eq(["out/iso/main.jsonld"])
  end

  it "states what it wrote and what it left out" do
    report = described_class.new
    report.written!("out/iso/main.jsonld")
    report.set_aside!("fax numbers", 3)
    report.defer!("members", 12)
    report.defer!("posts", 4)
    expect(report.to_s).to eq(
      "Wrote 1 organization documents\n" \
      "Set aside: fax numbers 3\n" \
      "Deferred: members 12, posts 4",
    )
  end

  it "states that nothing was set aside and nothing deferred" do
    report = described_class.new
    expect(report.to_s).to eq(
      "Wrote 0 organization documents\nSet aside nothing\nDeferred nothing",
    )
  end
end
