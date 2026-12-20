describe Relaton::Nema::Processor do
  subject(:processor) { described_class.new }

  it "declares the flavor" do
    expect(processor.short).to eq :relaton_nema
    expect(processor.prefix).to eq "NEMA"
    expect(processor.defaultprefix).to match "NEMA MG 10070-2026"
    expect(processor.defaultprefix).to match "ANSI NEMA MW 01000-2025"
    expect(processor.defaultprefix).to match "ANSI/ASHRAE/NEMA Standard 201-2016 (RA2020)"
    expect(processor.idtype).to eq "NEMA"
    expect(processor.datasets).to eq %w[nema-store]
  end

  it "#get delegates to Bibliography.get" do
    expect(Relaton::Nema::Bibliography).to receive(:get)
      .with("NEMA MG 10070-2026", "2026", {}).and_return :item
    expect(processor.get("NEMA MG 10070-2026", "2026", {})).to eq :item
  end

  it "#fetch_data delegates to DataFetcher.fetch" do
    require "relaton/nema/data_fetcher"
    expect(Relaton::Nema::DataFetcher).to receive(:fetch)
      .with("nema-store", output: "dir", format: "xml")
    processor.fetch_data "nema-store", output: "dir", format: "xml"
  end

  it "parses a NEMA reference into the Db cache key" do
    expect(processor.cache_pubid("NEMA MG 10070-2026"))
      .to be_a Pubid::Nema::Identifiers::Standard
  end

  it "parses the store's space form and the joint forms" do
    expect(processor.cache_pubid("ANSI NEMA MW 01000-2025").series).to eq "MW"
    expect(processor.cache_pubid("ANSI/NEMA C78.377-2017 (R2024)").year)
      .to eq "2017"
    expect(processor.cache_pubid("ANSI/ASHRAE/NEMA Standard 201-2016 (RA2020)")
      .copublishers.map(&:to_s)).to eq %w[ANSI ASHRAE]
  end

  it "reads YAML and XML" do
    yaml = File.read "fixtures/data/nema-mg-10070-2026.yaml", encoding: "UTF-8"
    item = processor.from_yaml yaml
    expect(item).to be_a Relaton::Nema::ItemData
    xml = Relaton::Nema::Bibdata.to_xml item
    expect(processor.from_xml(xml).docidentifier.first.content)
      .to eq "NEMA MG 10070-2026"
  end

  it "hashes Relaton::VERSION as its grammar hash" do
    expect(processor.grammar_hash).to eq Digest::MD5.hexdigest(Relaton::VERSION)
  end

  it "removes its index file" do
    index = instance_double Relaton::Index::Type
    expect(Relaton::Index).to receive(:find_or_create)
      .with(:nema, url: true, file: "#{Relaton::Nema::INDEXFILE}.yaml")
      .and_return index
    expect(index).to receive(:remove_file)
    processor.remove_index_file
  end
end
