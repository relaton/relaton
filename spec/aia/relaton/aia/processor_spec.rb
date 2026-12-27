describe Relaton::Aia::Processor do
  subject(:processor) { described_class.new }

  # The documents `#get` reads come from `fixtures/data/`, off the offline index
  # `spec/aia/support/webmock.rb` seeds.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Aia::ENDPOINT}data/}o).to_return do |req|
      file = File.join("fixtures", "data", File.basename(req.uri.path))
      File.exist?(file) ? { status: 200, body: File.read(file) } : { status: 404 }
    end
  end

  it "declares the flavor" do
    expect(processor.short).to eq :relaton_aia
    expect(processor.prefix).to eq "AIA"
    expect(processor.defaultprefix).to match "AIA/NAS 979"
    expect(processor.idtype).to eq "AIA"
    expect(processor.datasets).to eq %w[aia-nas-mailing]
  end

  it "owns the series tokens its standards print without the publisher token" do
    expect(processor.prefixes).to include "AIA", "NAS", "NASM", "MS"
  end

  it "#get answers the flavor's item for a designation" do
    item = processor.get "NAS 1514 Rev 3", nil, {}
    expect(item).to be_a Relaton::Aia::ItemData
    expect(item.docidentifier.first.content).to eq "NAS1514 Rev 3"
  end

  it "parses a reference into the Db cache key" do
    expect(processor.cache_pubid("NAS 1149 Rev 3"))
      .to be_a Pubid::Aia::Identifiers::PartStandard
  end

  it "reads YAML and XML" do
    yaml = File.read "fixtures/data/nas1514-rev-3.yaml", encoding: "UTF-8"
    item = processor.from_yaml yaml
    expect(item).to be_a Relaton::Aia::ItemData
    xml = Relaton::Aia::Bibdata.to_xml item
    expect(processor.from_xml(xml).docidentifier.first.content)
      .to eq "NAS1514 Rev 3"
  end

  it "hashes Relaton::VERSION as its grammar hash" do
    expect(processor.grammar_hash).to eq Digest::MD5.hexdigest(Relaton::VERSION)
  end

  it "removes its index file", :no_index_fixture do
    dir = Dir.mktmpdir("relaton-aia-remove")
    path = File.join(dir, "index-v2.yaml")
    index = Relaton::Index::Type.new(:aia, file: path)
    index.save
    expect(File.exist?(path)).to be true
    expect(Relaton::Index).to receive(:find_or_create)
      .with(:aia, url: true, file: "#{Relaton::Aia::INDEXFILE}.yaml")
      .and_return index
    processor.remove_index_file
    expect(File.exist?(path)).to be false
  end
end
