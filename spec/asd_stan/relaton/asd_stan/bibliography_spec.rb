describe Relaton::AsdStan::Bibliography do
  # Every example searches the offline `fixtures/index-v2.yaml`, seeded by
  # spec/asd_stan/support/webmock.rb, and reads documents from `fixtures/data/`.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::AsdStan::ENDPOINT}data/}o).to_return do |req|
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

  it "returns the S-Series specification for its own token" do
    expect(code("S1000D")).to eq "S1000D"
    expect(code("SX000i")).to eq "SX000i"
  end

  it "returns the edition of a dated reference" do
    expect(code("SM-0001 Issue C")).to eq "SM-0001 Issue C"
    expect(code("SM-0001 Issue B")).to eq "SM-0001 Issue B"
  end

  it "answers Simplified Technical English by its token" do
    expect(code("ASD-STE100")).to eq "ASD-STE100"
  end

  it "stamps the fetch date on the document it reads" do
    expect(described_class.get("S1000D").fetched).to eq Date.today.to_s
  end

  it "returns nil for a designation not in the index" do
    expect(code("S9999X")).to be_nil
  end

  it "returns nil for a designation the grammar cannot read" do
    expect(code("ASD S Series Checklist S1000D (V.1.0)")).to be_nil
    expect(code("ASD-STAN PD CEN 9100")).to be_nil
  end

  it "reads the data repo on its main branch" do
    expect(Relaton::AsdStan::ENDPOINT)
      .to eq "https://raw.githubusercontent.com/relaton/relaton-data-asd-stan/main/"
  end

  it "raises Relaton::RequestError when the data repo cannot be reached" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::AsdStan::ENDPOINT}}o).to_raise SocketError
    expect { code("S1000D") }.to raise_error Relaton::RequestError
  end

  it "raises Relaton::RequestError on a server error" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::AsdStan::ENDPOINT}}o).to_return status: 500
    expect { code("S1000D") }.to raise_error Relaton::RequestError, /500/
  end
end
