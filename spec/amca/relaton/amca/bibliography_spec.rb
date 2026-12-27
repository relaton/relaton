describe Relaton::Amca::Bibliography do
  # Every example searches the offline `fixtures/index-v2.yaml`, seeded by
  # spec/amca/support/webmock.rb, and reads documents from `fixtures/data/`.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Amca::ENDPOINT}data/}o).to_return do |req|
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

  it "returns a standard by its designation" do
    expect(code("AMCA Standard 803-26")).to eq "AMCA Standard 803-26"
    expect(code("ANSI/AMCA Standard 208-18")).to eq "ANSI/AMCA Standard 208-18"
  end

  it "returns a standard by the designation's own short form" do
    expect(code("AMCA 803-26")).to eq "AMCA Standard 803-26"
  end

  it "returns a publication, reaffirmation and all" do
    expect(code("AMCA Publication 200-95 (R2011)")).to eq "AMCA Publication 200-95 (R2011)"
  end

  it "stamps the fetch date on the document it reads" do
    expect(described_class.get("AMCA Standard 803-26").fetched).to eq Date.today.to_s
  end

  it "returns nil for a designation not in the index" do
    expect(code("AMCA Standard 999-26")).to be_nil
  end

  it "returns nil for a designation the grammar cannot read" do
    expect(code("AMCA CR-1")).to be_nil
  end

  it "reads the data repo on its main branch" do
    expect(Relaton::Amca::ENDPOINT)
      .to eq "https://raw.githubusercontent.com/relaton/relaton-data-amca/main/"
  end

  it "raises Relaton::RequestError when the data repo cannot be reached" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Amca::ENDPOINT}}o).to_raise SocketError
    expect { code("AMCA Standard 803-26") }.to raise_error Relaton::RequestError
  end

  it "raises Relaton::RequestError on a server error" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Amca::ENDPOINT}}o).to_return status: 500
    expect { code("AMCA Standard 803-26") }.to raise_error Relaton::RequestError, /500/
  end
end
