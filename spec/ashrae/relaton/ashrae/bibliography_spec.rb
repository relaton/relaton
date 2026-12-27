describe Relaton::Ashrae::Bibliography do
  # Every example searches the offline `fixtures/index-v2.yaml`, seeded by
  # spec/ashrae/support/webmock.rb, and reads documents from `fixtures/data/`.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Ashrae::ENDPOINT}data/}o).to_return do |req|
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
    expect(code("ASHRAE 62.1-2022")).to eq "ASHRAE Standard 62.1-2022"
    expect(code("ASHRAE 90.1-2019")).to eq "ASHRAE Standard 90.1-2019"
  end

  it "takes the year as an argument" do
    expect(code("ASHRAE 62.1", "2022")).to eq "ASHRAE Standard 62.1-2022"
  end

  it "returns a guideline by its designation" do
    expect(code("ASHRAE Guideline 36-2018")).to eq "ASHRAE Guideline 36-2018"
  end

  it "accepts a parsed pubid without mutating it" do
    pubid = Pubid::Ashrae.parse "ASHRAE 62.1"
    expect(code(pubid, "2022")).to eq "ASHRAE Standard 62.1-2022"
    expect(pubid.year).to be_nil
  end

  it "stamps the fetch date on the document it reads" do
    expect(described_class.get("ASHRAE 62.1-2022").fetched).to eq Date.today.to_s
  end

  it "returns nil for a designation not in the index" do
    expect(code("ASHRAE 999.9-2022")).to be_nil
  end

  it "returns nil for a designation the grammar cannot read" do
    expect(code("ASHRAE 62.1-2022 addendum a")).to be_nil
    expect(code("ASHRAE 1581-RP")).to be_nil
  end

  it "reads the data repo on its main branch" do
    expect(Relaton::Ashrae::ENDPOINT)
      .to eq "https://raw.githubusercontent.com/relaton/relaton-data-ashrae/main/"
  end

  it "raises Relaton::RequestError when the data repo cannot be reached" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Ashrae::ENDPOINT}}o).to_raise SocketError
    expect { code("ASHRAE 62.1-2022") }.to raise_error Relaton::RequestError
  end

  it "raises Relaton::RequestError on a server error" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Ashrae::ENDPOINT}}o).to_return status: 500
    expect { code("ASHRAE 62.1-2022") }.to raise_error Relaton::RequestError, /500/
  end
end
