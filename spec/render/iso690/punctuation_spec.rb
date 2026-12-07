# frozen_string_literal: true

require_relative "../spec_helper"

RSpec.describe Relaton::Render::Iso690::Punctuation do
  it "defaults to the ISO 690 Latin punctuation" do
    profile = described_class.new
    expect(profile.period).to eq "."
    expect(profile.comma).to eq ","
    expect(profile.colon).to eq ":"
    expect(profile.semicolon).to eq ";"
    expect(profile.open_paren).to eq "("
    expect(profile.close_paren).to eq ")"
    expect(profile.separator_space).to eq " "
    expect(profile.serial_separator).to eq ", "
    expect(profile.sentence_separator).to eq ". "
  end

  # An empty declaration stands: a pack whose fullwidth separators take no
  # space after them declares that, and no default may override it
  it "keeps an empty declaration over the default" do
    profile = described_class.new("comma" => "，", "period" => "。",
                                  "separator-space" => "")
    expect(profile.separator_space).to eq ""
    expect(profile.serial_separator).to eq "，"
    expect(profile.sentence_separator).to eq "。"
  end

  it "declines a separator the pack leaves empty" do
    profile = described_class.new("semicolon" => "")
    expect(profile.separators).to eq %w[. , :]
    expect("a:b").to match(profile.separator_class)
    expect("a;b").not_to match(profile.separator_class)
  end

  it "escapes the separator characters into one alternation" do
    profile = described_class.new
    expect("A. B").to match(profile.separator_class)
    expect("A,B").to match(profile.separator_class)
    expect("A:B").to match(profile.separator_class)
    expect("A;B").to match(profile.separator_class)
    expect("A-B").not_to match(profile.separator_class)
  end

  # A Latin-script template renders over a non-Latin pack: both pairs count
  it "counts the profile's parens and the ASCII pair once each" do
    expect(described_class.new.opening).to eq ["("]
    expect(described_class.new.closing).to eq [")"]
    profile = described_class.new("open-paren" => "（", "close-paren" => "）")
    expect(profile.opening).to eq ["（", "("]
    expect(profile.closing).to eq ["）", ")"]
  end
end
