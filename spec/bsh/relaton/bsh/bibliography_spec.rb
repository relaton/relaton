# frozen_string_literal: true

RSpec.describe Relaton::Bsh::Bibliography do
  let(:index_zip) do
    File.binread File.expand_path("../../fixtures/index-v2.zip", __dir__)
  end

  let(:record_yaml) do
    {
      "id" => "BSH 20061",
      "type" => "standard",
      "title" => [
        { "language" => "de", "content" => "Nordsee-Handbuch, südöstlicher Teil" },
        { "language" => "de", "content" => "Lister Tief bis Ems", "type" => "subtitle" },
      ],
      "docidentifier" => [
        { "content" => "BSH 20061", "type" => "BSH", "primary" => true },
        { "content" => "978-3-96490-378-5", "type" => "ISBN" },
      ],
      "date" => [{ "type" => "published", "at" => "2026-09-04" }],
      "edition" => "9",
      "ext" => {
        "format" => "Ringbuch - 400 Seiten - DIN A4",
        "price" => "60,00 EUR",
        "completed_with" => '"Nachrichten für Seefahrer" No. 28 of 10 July 2026',
        "publisher_ref" => "Referat N23, Hamburg und Rostock",
      },
    }.to_yaml
  end

  before do
    stub_request(:get, "#{described_class::ENDPOINT}index-v2.zip")
      .to_return(status: 200, body: index_zip)
    stub_request(:get, "#{described_class::ENDPOINT}data/20061-nordsee-handbuch.yaml")
      .to_return(status: 200, body: record_yaml)
  end

  it "resolves a canonical reference and returns the record" do
    item = described_class.get("BSH 20061")
    expect(item).to be_a(Relaton::Bsh::ItemData)
    expect(item.docidentifier.first.content).to eq "BSH 20061"
    expect(item.docidentifier.first.pubid).to be_a(Pubid::Bsh::Identifier)
    expect(item.title.first.content.to_s).to eq "Nordsee-Handbuch, südöstlicher Teil"
    expect(item.date.first.at.to_s).to eq "2026-09-04"
    expect(item.edition.content).to eq "9"
    expect(item.ext.format).to eq "Ringbuch - 400 Seiten - DIN A4"
    expect(item.ext.price).to eq "60,00 EUR"
    expect(item.fetched).to eq Date.today.to_s
  end

  it "accepts a parsed pubid without a second parse" do
    pubid = Pubid::Bsh::Identifier.parse "BSH 20061"
    expect(described_class.get(pubid).docidentifier.first.content).to eq "BSH 20061"
  end

  it "returns nil and logs Not found when no row matches" do
    expect do
      expect(described_class.get("BSH 50001")).to be_nil
    end.to output(/\[relaton-bsh\] INFO: \(BSH 50001\) Not found\./)
      .to_stderr_from_any_process
  end

  it "returns nil for an unparseable reference" do
    expect { expect(described_class.get("BSH not-a-number")).to be_nil }
      .not_to raise_error
  end

  it "raises RequestError on a non-200 record response" do
    stub_request(:get, "#{described_class::ENDPOINT}data/20061-nordsee-handbuch.yaml")
      .to_return(status: 404, body: "Not Found")
    expect { described_class.get("BSH 20061") }
      .to raise_error(Relaton::RequestError, /HTTP 404/)
  end
end
