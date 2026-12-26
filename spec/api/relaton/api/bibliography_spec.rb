describe Relaton::Api::Bibliography do
  # Every example searches the offline `fixtures/index-v2.yaml`, seeded by
  # spec/api/support/webmock.rb, and reads documents from `fixtures/data/`.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Api::ENDPOINT}data/}o).to_return do |req|
      file = File.join("fixtures", "data", File.basename(req.uri.path))
      File.exist?(file) ? { status: 200, body: File.read(file) } : { status: 404 }
    end
  end

  def code(ref, year = nil)
    described_class.get(ref, year)&.docidentifier&.first&.content
  end

  it "returns the record for a designation of each series" do
    expect(code("API SPEC 5L")).to eq "API SPEC 5L"
    expect(code("API RP 14C")).to eq "API RP 14C"
    expect(code("API TR 1142")).to eq "API TR 1142"
  end

  it "selects nothing for a year argument, because no row carries one" do
    # An API designation prints no edition year (`API STD 650` is every
    # edition), so folding a year into the query narrows it to no row. The
    # record stays reachable undated; a dated lookup needs per-edition rows,
    # which is the producer's half.
    expect(code("API STD 650", "2020")).to be_nil
    expect(code("API STD 650")).to eq "API STD 650"
  end

  it "accepts a parsed pubid without mutating it" do
    pubid = Pubid::Api.parse "API STD 650"
    expect(code(pubid)).to eq "API STD 650"
    expect(pubid.to_hash).to eq("_type" => "pubid:api:standard", "number" => "650")
  end

  it "stamps the fetch date on the document it reads" do
    expect(described_class.get("API SPEC 5L").fetched).to eq Date.today.to_s
  end

  it "returns nil for a designation not in the index" do
    expect(code("API SPEC 9999")).to be_nil
  end

  it "returns nil for a designation the grammar cannot read" do
    expect(code("API Publ 4704")).to be_nil
    expect(code("NISO RP-30-2020")).to be_nil
  end

  it "raises Relaton::RequestError when the data repo cannot be reached" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Api::ENDPOINT}}o).to_raise SocketError
    expect { code("API SPEC 5L") }.to raise_error Relaton::RequestError
  end

  it "raises Relaton::RequestError on a server error" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Api::ENDPOINT}}o).to_return status: 500
    expect { code("API SPEC 5L") }.to raise_error Relaton::RequestError, /500/
  end
end
