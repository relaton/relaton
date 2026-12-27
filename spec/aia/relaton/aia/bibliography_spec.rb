describe Relaton::Aia::Bibliography do
  # Every example searches the offline `fixtures/index-v2.yaml`, seeded by
  # spec/aia/support/webmock.rb, and reads documents from `fixtures/data/`.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Aia::ENDPOINT}data/}o).to_return do |req|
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

  it "returns the standard for its designation and revision" do
    expect(code("NAS 1514 Rev 3")).to eq "NAS1514 Rev 3"
    expect(code("NAS1121-NAS1128 Rev 15")).to eq "NAS1121-NAS1128 Rev 15"
  end

  it "returns the standard for the designation alone" do
    expect(code("NAS 1514")).to eq "NAS1514 Rev 3"
    expect(code("NASM 320")).to eq "NASM320 Rev 4"
  end

  it "accepts a parsed pubid without mutating it" do
    pubid = Pubid::Aia::Identifier.parse "NAS1514"
    expect(code(pubid)).to eq "NAS1514 Rev 3"
    expect(pubid.revision).to be_nil
  end

  it "stamps the fetch date on the document it reads" do
    expect(described_class.get("NAS 1514 Rev 3").fetched).to eq Date.today.to_s
  end

  it "returns nil for a designation not in the index" do
    expect(code("NAS 99999")).to be_nil
  end

  it "returns nil for a designation the grammar cannot read" do
    expect(code("AIA 1149")).to be_nil
    expect(code("NAS 1149 Rev 3 (2019)")).to be_nil
  end

  it "reads the data repo on its main branch" do
    expect(Relaton::Aia::ENDPOINT)
      .to eq "https://raw.githubusercontent.com/relaton/relaton-data-aia/main/"
  end

  it "raises Relaton::RequestError when the data repo cannot be reached" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Aia::ENDPOINT}}o).to_raise SocketError
    expect { code("NAS 1514 Rev 3") }.to raise_error Relaton::RequestError
  end

  it "raises Relaton::RequestError on a server error" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Aia::ENDPOINT}}o).to_return status: 500
    expect { code("NAS 1514 Rev 3") }.to raise_error Relaton::RequestError, /500/
  end
end
