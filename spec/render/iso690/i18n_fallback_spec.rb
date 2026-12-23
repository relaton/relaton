require_relative "../spec_helper"

RSpec.describe Relaton::Render::Iso690::I18n do
  describe ".load" do
    it "keeps the requested language when the pack falls back to en" do
      expect(described_class.load("ja").lang).to eq("ja")
    end

    it "keeps the pack language when the pack exists" do
      expect(described_class.load("fr").lang).to eq("fr")
    end

    it "maps an ISO 639-2 language to its pack without a warning" do
      expect { described_class.load("eng") }.not_to output.to_stderr
      expect(described_class.load("eng").lang).to eq("en")
      expect(described_class.load("fra").lang).to eq("fr")
      expect(described_class.load("jpn").lang).to eq("ja")
    end

    it "keeps a region-qualified pack code" do
      expect(described_class.load("zh-Hant").lang).to eq("zh-Hant")
    end
  end
end
