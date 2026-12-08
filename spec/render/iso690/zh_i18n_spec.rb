require_relative "../spec_helper"

RSpec.describe Relaton::Render::Iso690::I18n do
  it "loads the Chinese declarations instead of falling back to en" do
    i18n = described_class.load("zh")
    expect(i18n.lang).to eq("zh")
    expect(i18n.label("viewed")).to eq("引用日期")
    expect(i18n.label("no_place")).to eq("出版地不详")
    expect(i18n.label("others")).to eq("等")
    expect(i18n.label("date_range")).to eq("～")
  end

  it "declares the GB/T 7714 lead before the 文献类型标识 as empty" do
    i18n = described_class.load("zh")
    expect(i18n.punct_fetch("medium-lead-space", " ")).to eq("")
    expect(i18n.punct_fetch("cjk-latin-separator", " ")).to eq("")
  end

  it "keeps the half-width field separators the standard prints" do
    i18n = described_class.load("zh")
    expect(i18n.punctuation.serial_separator).to eq(", ")
    expect(i18n.punctuation.sentence_separator).to eq(". ")
  end

  it "keeps the ISO 690 space in the Latin default" do
    expect(described_class.load("en").punct_fetch("medium-lead-space", " ")).to eq(" ")
  end

  it "resolves Traditional Chinese to the fullwidth pack" do
    i18n = described_class.load("zh-Hant")
    expect(i18n.lang).to eq("zh-Hant")
    expect(i18n.label("no_place")).to eq("出版地不詳")
    expect(i18n.label("medium_website")).to eq("[連線]")
  end

  it "gives Traditional Chinese the fullwidth separators with no following space" do
    i18n = described_class.load("zh-Hant")
    expect(i18n.punctuation.serial_separator).to eq("，")
    expect(i18n.punctuation.sentence_separator).to eq("。")
    expect(i18n.punct_fetch("medium-lead-space", " ")).to eq("")
  end
end

RSpec.describe Relaton::Render::Iso690::Elements::Medium do
  def model(genre, type)
    medium = Struct.new(:genre).new(genre)
    Struct.new(:medium, :type).new(medium, type)
  end

  it "carries no space before the marker in Chinese" do
    element = described_class.new(model("online", "website"), style: nil,
                                  i18n: Relaton::Render::Iso690::I18n.load("zh"))
    expect(element.render).to eq("[online]")
  end

  it "keeps the space before the marker in the Latin default" do
    element = described_class.new(model("online", "website"), style: nil,
                                  i18n: Relaton::Render::Iso690::I18n.load("en"))
    expect(element.render).to eq(" [online]")
  end
end
