describe Relaton::Csa::Bibliography do
  # Every example searches the offline `fixtures/index-v2.yaml`, seeded by
  # spec/csa/support/webmock.rb, and reads documents from `fixtures/data/`.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Csa::ENDPOINT}data/}o).to_return do |req|
      file = File.join("fixtures", "data", File.basename(req.uri.path))
      if File.exist?(file)
        { status: 200, body: File.read(file) }
      else
        { status: 404 }
      end
    end
  end

  def code(ref, year = nil)
    described_class.get(ref, year)&.docidentifier&.first&.content
  end

  it "returns the edition of a dated reference" do
    expect(code("CSA A123.1:19")).to eq "CSA A123.1:19"
    expect(code("CSA C22.1-21")).to eq "CSA C22.1-21"
  end

  it "returns a Canadian-adopted standard" do
    expect(code("CAN/CSA-Z662")).to eq "CAN/CSA-Z662"
  end

  it "accepts a parsed pubid without mutating it" do
    pubid = Pubid::Csa.parse "CSA A123.1"
    expect(code(pubid, "2019")).to eq "CSA A123.1:19"
    expect(pubid.year).to be_nil
  end

  it "stamps the fetch date on the document it reads" do
    expect(described_class.get("CSA A123.1:19").fetched).to eq Date.today.to_s
  end

  it "returns nil for a designation not in the index" do
    expect(code("CSA Z999:19")).to be_nil
  end

  it "returns nil for a designation the grammar cannot read" do
    expect(code("CSA SPE-100")).to be_nil
  end

  it "reads the data repo on its main branch" do
    expect(Relaton::Csa::ENDPOINT)
      .to eq "https://raw.githubusercontent.com/relaton/relaton-data-csa/main/"
  end

  it "raises Relaton::RequestError when the data repo cannot be reached" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Csa::ENDPOINT}}o).to_raise SocketError
    expect { code("CSA A123.1:19") }.to raise_error Relaton::RequestError
  end

  it "raises Relaton::RequestError on a server error" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Csa::ENDPOINT}}o).to_return status: 500
    expect { code("CSA A123.1:19") }.to raise_error Relaton::RequestError, /500/
  end
end
