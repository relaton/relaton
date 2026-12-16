# frozen_string_literal: true

RSpec.describe Relaton::Bsh::Item do
  let(:yaml) do
    {
      "id" => "BSH 20061",
      "type" => "standard",
      "title" => [{ "language" => "de", "content" => "Nordsee-Handbuch, südöstlicher Teil" }],
      "docidentifier" => [
        { "content" => "BSH 20061", "type" => "BSH", "primary" => true },
      ],
      "date" => [{ "type" => "published", "at" => "2026-09-04" }],
      "edition" => "9",
      "ext" => { "format" => "Ringbuch", "price" => "60,00 EUR" },
    }.to_yaml
  end

  it "parses a BSH record into the flavor model" do
    item = described_class.from_yaml(yaml)
    expect(item).to be_a(Relaton::Bsh::ItemData)
    expect(item.docidentifier.first.content).to eq "BSH 20061"
    expect(item.title.first.content.to_s).to eq "Nordsee-Handbuch, südöstlicher Teil"
    expect(item.date.first.at.to_s).to eq "2026-09-04"
    expect(item.edition.content).to eq "9"
    expect(item.ext.format).to eq "Ringbuch"
    expect(item.ext.price).to eq "60,00 EUR"
  end

  it "writes the custom extension in bibdata XML" do
    xml = described_class.from_yaml(yaml).to_xml(bibdata: true)
    expect(xml).to include("<docidentifier type=\"BSH\" primary=\"true\">BSH 20061</docidentifier>")
    expect(xml).to include("<format>Ringbuch</format>")
    expect(xml).to include("<price>60,00 EUR</price>")
  end
end
