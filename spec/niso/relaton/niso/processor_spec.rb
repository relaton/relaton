describe Relaton::Niso::Processor do
  subject(:processor) { described_class.new }

  it "declares the flavor" do
    expect(processor.short).to eq :relaton_niso
    expect(processor.prefix).to eq "NISO"
    expect(processor.defaultprefix).to match "NISO RP-30-2020"
    expect(processor.idtype).to eq "NISO"
    expect(processor.datasets).to eq %w[niso-crossref]
  end

  it "#get delegates to Bibliography.get" do
    expect(Relaton::Niso::Bibliography).to receive(:get)
      .with("NISO RP-30-2020", "2020", {}).and_return :item
    expect(processor.get("NISO RP-30-2020", "2020", {})).to eq :item
  end

  it "#fetch_data delegates to DataFetcher.fetch" do
    require "relaton/niso/data_fetcher"
    expect(Relaton::Niso::DataFetcher).to receive(:fetch)
      .with("niso-crossref", output: "dir", format: "xml")
    processor.fetch_data "niso-crossref", output: "dir", format: "xml"
  end

  it "parses a NISO reference into the Db cache key" do
    expect(processor.cache_pubid("NISO RP-30-2020"))
      .to be_a Pubid::Niso::Identifiers::Rp
    expect(processor.cache_pubid("NISO RP-2005-02").year_first).to eq true
  end

  it "parses a joint ANSI/NISO reference for the co-publisher lookup" do
    pubid = processor.cache_pubid "ANSI/NISO Z39.88-2004 (R2010)"
    expect(pubid).to be_a Pubid::Ansi::Identifiers::Standard
    expect(pubid.copublishers.map(&:to_s)).to eq ["NISO"]
  end

  it "does not claim an ANSI reference that is not co-published with NISO" do
    expect(processor.cache_pubid("ANSI/IEEE 528")).to be_nil
  end

  it "reads YAML and XML" do
    yaml = File.read "fixtures/data/niso-rp-30-2020.yaml", encoding: "UTF-8"
    item = processor.from_yaml yaml
    expect(item).to be_a Relaton::Niso::ItemData
    xml = Relaton::Niso::Bibdata.to_xml item
    expect(processor.from_xml(xml).docidentifier.first.content)
      .to eq "NISO RP-30-2020"
  end

  it "hashes Relaton::VERSION as its grammar hash" do
    expect(processor.grammar_hash).to eq Digest::MD5.hexdigest(Relaton::VERSION)
  end

  it "removes its index file" do
    index = instance_double Relaton::Index::Type
    expect(Relaton::Index).to receive(:find_or_create)
      .with(:niso, url: true, file: "#{Relaton::Niso::INDEXFILE}.yaml")
      .and_return index
    expect(index).to receive(:remove_file)
    processor.remove_index_file
  end
end
