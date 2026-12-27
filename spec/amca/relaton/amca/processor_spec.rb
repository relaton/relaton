describe Relaton::Amca::Processor do
  subject(:processor) { described_class.new }

  # The documents `#get` reads come from `fixtures/data/`, off the offline index
  # `spec/amca/support/webmock.rb` seeds.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Amca::ENDPOINT}data/}o).to_return do |req|
      file = File.join("fixtures", "data", File.basename(req.uri.path))
      File.exist?(file) ? { status: 200, body: File.read(file) } : { status: 404 }
    end
  end

  it "declares the flavor" do
    expect(processor.short).to eq :relaton_amca
    expect(processor.prefix).to eq "AMCA"
    expect(processor.defaultprefix).to match "AMCA Standard 803-26"
    expect(processor.defaultprefix).to match "ANSI/AMCA Standard 208-18"
    expect(processor.idtype).to eq "AMCA"
    expect(processor.datasets).to eq %w[amca-catalogue]
  end

  it "#get answers the flavor's item for a designation" do
    item = processor.get "AMCA Standard 803-26", nil, {}
    expect(item).to be_a Relaton::Amca::ItemData
    expect(item.docidentifier.first.content).to eq "AMCA Standard 803-26"
  end

  it "parses a reference into the Db cache key" do
    expect(processor.cache_pubid("AMCA Standard 803-26"))
      .to be_a Pubid::Amca::Identifiers::Standard
  end

  it "reads YAML and XML" do
    yaml = File.read "fixtures/data/amca-standard-803-26.yaml", encoding: "UTF-8"
    item = processor.from_yaml yaml
    expect(item).to be_a Relaton::Amca::ItemData
    xml = Relaton::Amca::Bibdata.to_xml item
    expect(processor.from_xml(xml).docidentifier.first.content)
      .to eq "AMCA Standard 803-26"
  end

  it "hashes Relaton::VERSION as its grammar hash" do
    expect(processor.grammar_hash).to eq Digest::MD5.hexdigest(Relaton::VERSION)
  end

  it "removes its index file", :no_index_fixture do
    dir = Dir.mktmpdir("relaton-amca-remove")
    path = File.join(dir, "index-v2.yaml")
    index = Relaton::Index::Type.new(:amca, file: path)
    index.save
    expect(File.exist?(path)).to be true
    expect(Relaton::Index).to receive(:find_or_create)
      .with(:amca, url: true, file: "#{Relaton::Amca::INDEXFILE}.yaml")
      .and_return index
    processor.remove_index_file
    expect(File.exist?(path)).to be false
  end
end
