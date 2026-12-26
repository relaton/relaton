describe Relaton::Astm::Bibliography do
  # Every example searches the offline `fixtures/index-v2.yaml`, seeded by
  # spec/astm/support/webmock.rb, and reads documents from `fixtures/data/`.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Astm::ENDPOINT}data/}o).to_return do |req|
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

  it "returns the newest edition for an undated reference" do
    expect(code("ASTM A0964/A0964M")).to eq "ASTM A0964/A0964M-23"
  end

  it "returns the edition of a dated reference" do
    expect(code("ASTM A0964/A0964M-96")).to eq "ASTM A0964/A0964M-96"
    expect(code("ASTM F0136-11")).to eq "ASTM F0136-11"
  end

  it "takes the year as an argument" do
    expect(code("ASTM A0964/A0964M", "1996")).to eq "ASTM A0964/A0964M-96"
  end

  it "accepts a parsed pubid without mutating it" do
    pubid = Pubid::Astm.parse "ASTM A0964/A0964M"
    expect(code(pubid, "1996")).to eq "ASTM A0964/A0964M-96"
    expect(pubid.year).to be_nil
  end

  it "stamps the fetch date on the document it reads" do
    expect(described_class.get("ASTM F0136-11").fetched).to eq Date.today.to_s
  end

  it "returns nil for a designation not in the index" do
    expect(code("ASTM F9999-11")).to be_nil
  end

  it "returns nil for a designation the grammar cannot read" do
    # The reaffirmed form is stored but unindexed until the grammar reads it.
    expect(code("ASTM D6973-14R24")).to be_nil
    expect(code("NISO RP-30-2020")).to be_nil
  end

  it "reads the data repo on its main branch" do
    expect(Relaton::Astm::ENDPOINT)
      .to eq "https://raw.githubusercontent.com/relaton/relaton-data-astm/main/"
  end

  it "raises Relaton::RequestError when the data repo cannot be reached" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Astm::ENDPOINT}}o).to_raise SocketError
    expect { code("ASTM F0136-11") }.to raise_error Relaton::RequestError
  end

  it "raises Relaton::RequestError on a server error" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Astm::ENDPOINT}}o).to_return status: 500
    expect { code("ASTM F0136-11") }.to raise_error Relaton::RequestError, /500/
  end
end
