describe Relaton::Ashrae::Processor do
  subject(:processor) { described_class.new }

  # The documents `#get` reads come from `fixtures/data/`, off the offline index
  # `spec/ashrae/support/webmock.rb` seeds.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Ashrae::ENDPOINT}data/}o).to_return do |req|
      file = File.join("fixtures", "data", File.basename(req.uri.path))
      File.exist?(file) ? { status: 200, body: File.read(file) } : { status: 404 }
    end
  end

  it "declares the flavor" do
    expect(processor.short).to eq :relaton_ashrae
    expect(processor.prefix).to eq "ASHRAE"
    expect(processor.defaultprefix).to match "ASHRAE 62.1-2022"
    expect(processor.defaultprefix).to match "ANSI/ASHRAE Standard 62.1-2022"
    expect(processor.idtype).to eq "ASHRAE"
    expect(processor.datasets).to eq %w[ashrae-catalogue]
  end

  it "owns the joint ANSI/ASHRAE prefix through pubid" do
    expect(processor.prefixes).to include "ASHRAE", "ANSI/ASHRAE"
  end

  it "#get answers the flavor's item for a designation" do
    item = processor.get "ASHRAE 62.1-2022", nil, {}
    expect(item).to be_a Relaton::Ashrae::ItemData
    expect(item.docidentifier.first.content).to eq "ASHRAE Standard 62.1-2022"
  end

  it "parses a reference into the Db cache key" do
    expect(processor.cache_pubid("ASHRAE 62.1-2022"))
      .to be_a Pubid::Ashrae::Identifiers::Standard
  end

  it "reads YAML and XML" do
    yaml = File.read "fixtures/data/ashrae-standard-62-1-2022.yaml", encoding: "UTF-8"
    item = processor.from_yaml yaml
    expect(item).to be_a Relaton::Ashrae::ItemData
    xml = Relaton::Ashrae::Bibdata.to_xml item
    expect(processor.from_xml(xml).docidentifier.first.content)
      .to eq "ASHRAE Standard 62.1-2022"
  end

  it "hashes Relaton::VERSION as its grammar hash" do
    expect(processor.grammar_hash).to eq Digest::MD5.hexdigest(Relaton::VERSION)
  end

  it "removes its index file", :no_index_fixture do
    dir = Dir.mktmpdir("relaton-ashrae-remove")
    path = File.join(dir, "index-v2.yaml")
    index = Relaton::Index::Type.new(:ashrae, file: path)
    index.save
    expect(File.exist?(path)).to be true
    expect(Relaton::Index).to receive(:find_or_create)
      .with(:ashrae, url: true, file: "#{Relaton::Ashrae::INDEXFILE}.yaml")
      .and_return index
    processor.remove_index_file
    expect(File.exist?(path)).to be false
  end
end
