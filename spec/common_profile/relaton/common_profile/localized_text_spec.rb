# frozen_string_literal: true

require "json"

RSpec.describe Relaton::CommonProfile::LocalizedText do
  let(:text_class) { described_class }
  let(:string_class) { Relaton::CommonProfile::LocalizedString }

  it "serializes a text of one locale with no stated locale as a string" do
    text = text_class.cast("ISO/IEC JTC 1")
    expect(text.to_json).to eq("ISO/IEC JTC 1")
    expect(text_class.from_json("ISO/IEC JTC 1").to_json).to eq("ISO/IEC JTC 1")
  end

  it "serializes a text of one stated locale as an object" do
    text = text_class.cast([{ "@value" => "JTC 1", "@language" => "en" }])
    expect(text.to_json).to eq({ "@value" => "JTC 1", "@language" => "en" })
  end

  it "serializes a text of several locales as an array, in preference order" do
    text = text_class.cast([
                             { "@value" => "Standards", "@language" => "en" },
                             { "@value" => "Normes", "@language" => "fr" },
                             { "@value" => "規格", "@language" => "ja" },
                           ])
    emitted = text.to_json
    expect(emitted.length).to eq(3)
    expect(emitted.map { |entry| entry["@value"] })
      .to eq(["Standards", "Normes", "規格"])
    expect(text_class.from_json(emitted).to_json).to eq(emitted)
  end

  it "reads a bare string, an object and an array as the same model" do
    expect(text_class.cast("Norms").strings.first.value).to eq("Norms")
    expect(text_class.from_json({ "@value" => "Norms" }).strings.first.value)
      .to eq("Norms")
    expect(text_class.cast([{ "@value" => "Norms" }]).strings.length).to eq(1)
  end

  it "keeps the language and the script of every string it reads" do
    text = text_class.cast([
                             { "@value" => "名前", "@language" => "ja",
                               "@script" => "Jpan" },
                           ])
    string = text.strings.first
    expect(string.language).to eq("ja")
    expect(string.script).to eq("Jpan")
  end

  it "presents the first string as the preferred one" do
    text = text_class.cast([
                             { "@value" => "Normes", "@language" => "fr" },
                             { "@value" => "Norms", "@language" => "en" },
                           ])
    expect(text.to_s).to eq("Normes")
  end

  it "states no text for a value that carries none" do
    expect(text_class.cast(nil)).to be_nil
    expect(text_class.cast([])).to be_nil
  end

  it "is invalid where a string it carries states no text" do
    empty = string_class.new(language: "en")
    expect(text_class.new([empty]).valid?).to be(false)
    expect(text_class.cast("Norms").valid?).to be(true)
  end

  it "serializes a single-locale text through a carrying model as a string" do
    info = Relaton::CommonProfile::OrganizationalInformation.from_hash(
      "name" => "ISO/IEC JTC 1",
    )
    expect(info.to_json).to include('"name":"ISO/IEC JTC 1"')
  end
end
