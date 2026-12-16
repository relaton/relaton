# frozen_string_literal: true

RSpec.describe Relaton::Bsh::Ext do
  it "round-trips the BSH catalogue fields through YAML" do
    ext = described_class.from_yaml({
      "format" => "Ringbuch - 400 Seiten - DIN A4",
      "price" => "60,00 EUR",
      "completed_with" => "NfS 28",
      "publisher_ref" => "Referat N23",
      "note" => "Laufend aktuelle Ausgabe",
    }.to_yaml)
    expect(ext.format).to eq "Ringbuch - 400 Seiten - DIN A4"
    expect(ext.price).to eq "60,00 EUR"
    expect(ext.completed_with).to eq "NfS 28"
    expect(ext.publisher_ref).to eq "Referat N23"
    expect(ext.note).to eq "Laufend aktuelle Ausgabe"

    rebuilt = described_class.from_yaml(ext.to_yaml)
    expect(rebuilt.to_yaml).to eq(ext.to_yaml)
  end
end
