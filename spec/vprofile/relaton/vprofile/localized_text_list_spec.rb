# frozen_string_literal: true

require "json"

RSpec.describe Relaton::VProfile::LocalizedTextList do
  it "carries the localized texts of one entry of a member that repeats " \
     "the localized text" do
    entry = described_class.new(
      [{ "@value" => "il/elle", "@language" => "fr" }, "they/them"],
    )
    expect(entry.texts.map(&:to_s)).to eq(["il/elle", "they/them"])
    expect(entry.texts.first.strings.first.language).to eq("fr")
    expect(entry.to_s).to eq("il/elle")
  end

  it "writes the entry as the JSON value the member carries it with: a " \
     "string where the locale is not stated, an embedded localized " \
     "string where one is, and an array of embedded localized strings " \
     "where several are" do
    entry = described_class.new([{ "@value" => "il/elle",
                                   "@language" => "fr" }])
    expect(json_value.call(entry.to_json))
      .to eq({ "@value" => "il/elle", "@language" => "fr" })
    plain = described_class.new("they/them")
    expect(json_value.call(plain.to_json)).to eq("they/them")
    locales = described_class.new([
                                    Relaton::VProfile::LocalizedString.new(
                                      value: "elle", language: "fr",
                                    ),
                                    Relaton::VProfile::LocalizedString.new(
                                      value: "she", language: "en",
                                    ),
                                  ])
    expect(json_value.call(locales.to_json)).to eq([
      { "@value" => "elle", "@language" => "fr" },
      { "@value" => "she", "@language" => "en" },
    ])
  end

  # The value a value type returns for JSON is the JSON of the value
  # itself where the framework splices it, and the value the framework
  # encodes where the framework encodes it; either way the member the
  # document states is the same JSON value.
  let(:json_value) do
    lambda do |json|
      return json unless json.is_a?(String)

      begin
        JSON.parse(json)
      rescue JSON::ParserError
        json
      end
    end
  end

  it "reads the entry back from the JSON value the member carries it with" do
    entry = described_class.new([{ "@value" => "il/elle",
                                   "@language" => "fr" }, "they/them"])
    read = described_class.from_json(json_value.call(entry.to_json))
    expect(read.texts.map(&:to_s)).to eq(%w[il/elle they/them])
  end

  it "states no text where the member carries none" do
    expect(described_class.cast(nil)).to be_nil
    expect(described_class.cast([])).to be_nil
    expect(described_class.cast("he/him").to_s).to eq("he/him")
    expect(described_class.cast(described_class.new("he/him")).texts.length)
      .to eq(1)
  end
end
