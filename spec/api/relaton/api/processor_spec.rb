describe Relaton::Api::Processor do
  subject(:processor) { described_class.new }

  # The documents `#get` reads come from `fixtures/data/`, off the offline index
  # `spec/api/support/webmock.rb` seeds.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Api::ENDPOINT}data/}o).to_return do |req|
      file = File.join("fixtures", "data", File.basename(req.uri.path))
      File.exist?(file) ? { status: 200, body: File.read(file) } : { status: 404 }
    end
  end

  it "declares the flavor" do
    expect(processor.short).to eq :relaton_api
    expect(processor.prefix).to eq "API"
    expect(processor.defaultprefix).to match "API SPEC 5L"
    expect(processor.idtype).to eq "API"
    expect(processor.datasets).to eq %w[api-catalogue]
  end

  it "#get answers the flavor's item for a designation" do
    item = processor.get "API SPEC 5L", nil, {}
    expect(item).to be_a Relaton::Api::ItemData
    expect(item.docidentifier.first.content).to eq "API SPEC 5L"
  end

  it "parses a reference into the Db cache key" do
    expect(processor.cache_pubid("API SPEC 5L"))
      .to be_a Pubid::Api::Identifiers::Specification
  end

  it "reads YAML and XML" do
    yaml = File.read "fixtures/data/api-spec-5l.yaml", encoding: "UTF-8"
    item = processor.from_yaml yaml
    expect(item).to be_a Relaton::Api::ItemData
    xml = Relaton::Api::Bibdata.to_xml item
    expect(processor.from_xml(xml).docidentifier.first.content).to eq "API SPEC 5L"
  end

  it "hashes Relaton::VERSION as its grammar hash" do
    expect(processor.grammar_hash).to eq Digest::MD5.hexdigest(Relaton::VERSION)
  end

  it "removes its index file", :no_index_fixture do
    dir = Dir.mktmpdir("relaton-api-remove")
    path = File.join(dir, "index-v2.yaml")
    index = Relaton::Index::Type.new(:api, file: path)
    index.save
    expect(File.exist?(path)).to be true
    expect(Relaton::Index).to receive(:find_or_create)
      .with(:api, url: true, file: "#{Relaton::Api::INDEXFILE}.yaml")
      .and_return index
    processor.remove_index_file
    expect(File.exist?(path)).to be false
  end
end
