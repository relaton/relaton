describe Relaton::Csa::Processor do
  subject(:processor) { described_class.new }

  # The documents `#get` reads come from `fixtures/data/`, off the offline index
  # `spec/csa/support/webmock.rb` seeds.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Csa::ENDPOINT}data/}o).to_return do |req|
      file = File.join("fixtures", "data", File.basename(req.uri.path))
      File.exist?(file) ? { status: 200, body: File.read(file) } : { status: 404 }
    end
  end

  it "declares the flavor" do
    expect(processor.short).to eq :relaton_csa
    expect(processor.prefix).to eq "CSA"
    expect(processor.defaultprefix).to match "CSA A123.1:19"
    expect(processor.defaultprefix).to match "CAN/CSA-Z662"
    expect(processor.idtype).to eq "CSA"
    expect(processor.datasets).to eq %w[csa-catalogue]
  end

  it "#get answers the flavor's item for a designation" do
    item = processor.get "CSA A123.1:19", nil, {}
    expect(item).to be_a Relaton::Csa::ItemData
    expect(item.docidentifier.first.content).to eq "CSA A123.1:19"
  end

  it "parses a reference into the Db cache key" do
    expect(processor.cache_pubid("CSA A123.1:19")).to be_a Pubid::Csa::Identifiers::Standard
  end

  it "reads YAML and XML" do
    yaml = File.read "fixtures/data/csa-a123-1-19.yaml", encoding: "UTF-8"
    item = processor.from_yaml yaml
    expect(item).to be_a Relaton::Csa::ItemData
    xml = Relaton::Csa::Bibdata.to_xml item
    expect(processor.from_xml(xml).docidentifier.first.content).to eq "CSA A123.1:19"
  end

  it "hashes Relaton::VERSION as its grammar hash" do
    expect(processor.grammar_hash).to eq Digest::MD5.hexdigest(Relaton::VERSION)
  end

  it "removes its index file", :no_index_fixture do
    dir = Dir.mktmpdir("relaton-csa-remove")
    path = File.join(dir, "index-v2.yaml")
    index = Relaton::Index::Type.new(:csa, file: path)
    index.save
    expect(File.exist?(path)).to be true
    expect(Relaton::Index).to receive(:find_or_create)
      .with(:csa, url: true, file: "#{Relaton::Csa::INDEXFILE}.yaml")
      .and_return index
    processor.remove_index_file
    expect(File.exist?(path)).to be false
  end
end
