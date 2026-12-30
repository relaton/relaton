# frozen_string_literal: true

RSpec.describe "Relaton::Bsh XML schema" do
  let(:schema) { Relaxng.new "../../grammar/relaton-bsh-compile.rng" }
  let(:complete_ext) do
    {
      "doctype" => { "content" => "handbook" },
      "flavor" => "bsh",
      "format" => "Ringbuch - 400 Seiten - DIN A4",
      "price" => "60,00 EUR",
    }
  end

  def schema_errors(ext)
    item = Relaton::Bsh::Item.from_yaml({
      "id" => "BSH 20061",
      "type" => "standard",
      "title" => [{ "language" => "de",
                    "content" => "Nordsee-Handbuch, südöstlicher Teil" }],
      "docidentifier" => [{ "content" => "BSH 20061", "type" => "BSH",
                            "primary" => true }],
      "date" => [{ "type" => "published", "at" => "2026-09-04" }],
      "edition" => "9",
      "ext" => ext,
    }.to_yaml)
    schema.validate(item.to_xml(bibdata: true))
  end

  it "validates a BSH record against the grammar" do
    expect(schema_errors(complete_ext)).to eq []
  end

  %w[doctype flavor].each do |required_element|
    it "rejects an ext without #{required_element}" do
      missing_element = /missing required element "#{required_element}"/
      expect(schema_errors(complete_ext.except(required_element)))
        .to include(a_hash_including(message: missing_element))
    end
  end
end
