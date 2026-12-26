describe Relaton::Aami::Processor do
  subject(:processor) { described_class.new }

  it "declares the flavor" do
    expect(processor.short).to eq :relaton_aami
    expect(processor.prefix).to eq "AAMI"
    expect(processor.defaultprefix).to match "AAMI TIR97:2019"
    expect(processor.idtype).to eq "AAMI"
    expect(processor.datasets).to eq %w[aami-crossref]
  end

  it "reads YAML and XML" do
    yaml = File.read "fixtures/data/aami-tir97-2019.yaml", encoding: "UTF-8"
    item = processor.from_yaml yaml
    expect(item).to be_a Relaton::Aami::ItemData
    xml = Relaton::Aami::Bibdata.to_xml item
    expect(processor.from_xml(xml).docidentifier.first.content)
      .to eq "AAMI TIR97:2019"
  end

  it "hashes Relaton::VERSION as its grammar hash" do
    expect(processor.grammar_hash).to eq Digest::MD5.hexdigest(Relaton::VERSION)
  end

  it "removes its index file", :no_index_fixture do
    dir = Dir.mktmpdir("relaton-aami-remove")
    path = File.join(dir, "index-v2.yaml")
    index = Relaton::Index::Type.new(:aami, file: path)
    index.save
    expect(File.exist?(path)).to be true
    expect(Relaton::Index).to receive(:find_or_create)
      .with(:aami, url: true, file: "#{Relaton::Aami::INDEXFILE}.yaml")
      .and_return index
    processor.remove_index_file
    expect(File.exist?(path)).to be false
  end

  # The index half of the flavor waits for `Pubid::Aami`: a reference cannot be
  # parsed into the Db cache key, and `get` cannot search, until it lands.
  describe "before Pubid::Aami lands" do
    # Decided per example: `Pubid` is not yet loaded when this file is read,
    # so a describe-level `defined?` let these run once the grammar landed.
    before(:each) do
      skip "Pubid::Aami has landed; these examples document the gap it closed" if defined?(::Pubid::Aami)
    end

    it "answers no cache key, so a reference is routed by its prefix" do
      expect(processor.cache_pubid("AAMI TIR97:2019")).to be_nil
    end

    it "answers no document, because no record can be indexed" do
      expect(processor.get("AAMI TIR97:2019", nil, {})).to be_nil
    end
  end
end
