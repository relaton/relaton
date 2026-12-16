# frozen_string_literal: true

RSpec.describe "Relaton::Bsh XML schema" do
  let(:schema) { Relaxng.new "../../grammar/relaton-bsh-compile.rng" }

  it "validates a BSH record against the grammar" do
    item = Relaton::Bsh::Item.from_yaml({
      "id" => "BSH 20061",
      "type" => "standard",
      "title" => [{ "language" => "de", "content" => "Nordsee-Handbuch, südöstlicher Teil" }],
      "docidentifier" => [{ "content" => "BSH 20061", "type" => "BSH", "primary" => true }],
      "date" => [{ "type" => "published", "at" => "2026-09-04" }],
      "edition" => "9",
      "ext" => {
        "format" => "Ringbuch - 400 Seiten - DIN A4",
        "price" => "60,00 EUR",
      },
    }.to_yaml)
    expect(schema.validate(item.to_xml(bibdata: true))).to eq []
  end
end
