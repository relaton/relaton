describe Relaton::AsdStan::Processor do
  subject(:processor) { described_class.new }

  # The documents `#get` reads come from `fixtures/data/`, off the offline index
  # `spec/asd_stan/support/webmock.rb` seeds.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::AsdStan::ENDPOINT}data/}o).to_return do |req|
      file = File.join("fixtures", "data", File.basename(req.uri.path))
      File.exist?(file) ? { status: 200, body: File.read(file) } : { status: 404 }
    end
  end

  it "declares the flavor" do
    expect(processor.short).to eq :relaton_asd_stan
    expect(processor.prefix).to eq "ASD-STAN"
    expect(processor.defaultprefix).to match "ASD-STAN EN 9100:2018"
    expect(processor.idtype).to eq "ASD-STAN"
    expect(processor.datasets).to eq %w[asd-stan-catalogue]
  end

  it "owns the tokens its programmes print without the publisher token" do
    expect(processor.prefixes).to include "ASD-STAN", "S1000D", "ASD-STE100", "SM-0001"
  end

  it "#get answers the flavor's item for a designation" do
    item = processor.get "S1000D", nil, {}
    expect(item).to be_a Relaton::AsdStan::ItemData
    expect(item.docidentifier.first.content).to eq "S1000D"
  end

  it "parses a reference into the Db cache key" do
    expect(processor.cache_pubid("S1000D"))
      .to be_a Pubid::AsdStan::Identifiers::IpsSpecification
  end

  it "reads YAML and XML" do
    yaml = File.read "fixtures/data/s1000d.yaml", encoding: "UTF-8"
    item = processor.from_yaml yaml
    expect(item).to be_a Relaton::AsdStan::ItemData
    xml = Relaton::AsdStan::Bibdata.to_xml item
    expect(processor.from_xml(xml).docidentifier.first.content).to eq "S1000D"
  end

  it "hashes Relaton::VERSION as its grammar hash" do
    expect(processor.grammar_hash).to eq Digest::MD5.hexdigest(Relaton::VERSION)
  end

  it "removes its index file", :no_index_fixture do
    dir = Dir.mktmpdir("relaton-asd-stan-remove")
    path = File.join(dir, "index-v2.yaml")
    index = Relaton::Index::Type.new("asd-stan", file: path)
    index.save
    expect(File.exist?(path)).to be true
    expect(Relaton::Index).to receive(:find_or_create)
      .with("asd-stan", url: true, file: "#{Relaton::AsdStan::INDEXFILE}.yaml")
      .and_return index
    processor.remove_index_file
    expect(File.exist?(path)).to be false
  end
end
