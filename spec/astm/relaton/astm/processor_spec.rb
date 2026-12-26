describe Relaton::Astm::Processor do
  subject(:processor) { described_class.new }

  # The documents `#get` reads come from `fixtures/data/`, off the offline index
  # `spec/astm/support/webmock.rb` seeds.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Astm::ENDPOINT}data/}o).to_return do |req|
      file = File.join("fixtures", "data", File.basename(req.uri.path))
      File.exist?(file) ? { status: 200, body: File.read(file) } : { status: 404 }
    end
  end

  it "declares the flavor" do
    expect(processor.short).to eq :relaton_astm
    expect(processor.prefix).to eq "ASTM"
    expect(processor.defaultprefix).to match "ASTM F0136-11"
    expect(processor.idtype).to eq "ASTM"
    expect(processor.datasets).to eq %w[astm-crossref]
  end

  it "#get answers the flavor's item for a designation" do
    item = processor.get "ASTM F0136-11", nil, {}
    expect(item).to be_a Relaton::Astm::ItemData
    expect(item.docidentifier.first.content).to eq "ASTM F0136-11"
  end

  it "parses a reference into the Db cache key" do
    expect(processor.cache_pubid("ASTM F0136-11"))
      .to be_a Pubid::Astm::Identifiers::Standard
  end

  it "reads YAML and XML" do
    yaml = File.read "fixtures/data/astm-f0136-11.yaml", encoding: "UTF-8"
    item = processor.from_yaml yaml
    expect(item).to be_a Relaton::Astm::ItemData
    xml = Relaton::Astm::Bibdata.to_xml item
    expect(processor.from_xml(xml).docidentifier.first.content)
      .to eq "ASTM F0136-11"
  end

  it "hashes Relaton::VERSION as its grammar hash" do
    expect(processor.grammar_hash).to eq Digest::MD5.hexdigest(Relaton::VERSION)
  end

  it "removes its index file", :no_index_fixture do
    dir = Dir.mktmpdir("relaton-astm-remove")
    path = File.join(dir, "index-v2.yaml")
    index = Relaton::Index::Type.new(:astm, file: path)
    index.save
    expect(File.exist?(path)).to be true
    expect(Relaton::Index).to receive(:find_or_create)
      .with(:astm, url: true, file: "#{Relaton::Astm::INDEXFILE}.yaml")
      .and_return index
    processor.remove_index_file
    expect(File.exist?(path)).to be false
  end
end
