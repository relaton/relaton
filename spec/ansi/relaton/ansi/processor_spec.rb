require "relaton/ansi/processor"

RSpec.describe Relaton::Ansi::Processor do
  subject(:processor) { described_class.new }

  it "is registered under its short name" do
    expect(processor.short).to eq :relaton_ansi
  end

  it "owns the ANSI prefixes, the joint forms included" do
    expect(processor.prefixes).to include "ANSI", "ANSI/ASHRAE"
  end

  it "keys its cache with the ANSI pubid" do
    expect(processor.pubid_class).to eq Pubid::Ansi::Identifier
  end

  describe "#get" do
    it "answers nil: the catalogue is empty" do
      expect(processor.get("ANSI C63.4", nil, {})).to be_nil
    end
  end

  describe "#copublishers" do
    it "names the co-publisher the parse names" do
      pubid = Pubid::Ansi::Identifier.parse "ANSI/IEEE 528"

      expect(processor.copublishers(pubid)).to eq ["IEEE"]
    end

    it "names every co-publisher of a chain, in the printed order" do
      pubid = Pubid::Ansi::Identifier.parse "ANSI/ASHRAE/IES 90.1-2019"

      expect(processor.copublishers(pubid)).to eq %w[ASHRAE IES]
    end

    it "names IEEE for a bare designation, which the parse gives none" do
      pubid = Pubid::Ansi::Identifier.parse "ANSI C63.4"

      expect(processor.copublishers(pubid)).to eq ["IEEE"]
    end
  end

  describe "#from_xml" do
    it "reads a plain bibliographic item" do
      item = processor.from_xml(<<~XML)
        <bibitem type="standard">
          <title>Methods of Measurement of Radio-Noise Power</title>
          <docidentifier type="ANSI" primary="true">ANSI C63.4</docidentifier>
        </bibitem>
      XML

      expect(item).to be_instance_of Relaton::Bib::ItemData
      expect(item.docidentifier.first.content).to eq "ANSI C63.4"
    end
  end

  describe "#grammar_hash" do
    it "stamps the gem version" do
      expect(processor.grammar_hash).to eq Digest::MD5.hexdigest(Relaton::VERSION)
    end
  end
end
