describe Relaton::Asme::Bibliography do
  # Every example searches the offline `fixtures/index-v2.yaml`, seeded by
  # spec/asme/support/webmock.rb, and reads documents from `fixtures/data/`.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Asme::ENDPOINT}data/}o).to_return do |req|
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
    expect(code("ASME B73.1")).to eq "ASME B73.1-2026"
  end

  it "returns the edition of a dated reference" do
    expect(code("ASME B73.1-2020")).to eq "ASME B73.1-2020"
    expect(code("ASME B18.3-2012")).to eq "ASME B18.3-2012"
  end

  it "takes the year as an argument" do
    expect(code("ASME B73.1", "2020")).to eq "ASME B73.1-2020"
  end

  it "accepts a parsed pubid without mutating it" do
    pubid = Pubid::Asme.parse "ASME B73.1"
    expect(code(pubid, "2020")).to eq "ASME B73.1-2020"
    expect(pubid.year).to be_nil
  end

  it "answers the co-published face under its printed designation" do
    expect(code("ASME A112.19.1/CSA B45.2")).to eq "ASME A112.19.1/CSA B45.2-2024"
  end

  it "answers a Spanish edition by its canonical designation" do
    expect(code("ASME Y14.5-2009 (SPANISH)")).to eq "ASME Y14.5-2009 (SPANISH)"
  end

  it "stamps the fetch date on the document it reads" do
    expect(described_class.get("ASME B18.3-2012").fetched).to eq Date.today.to_s
  end

  it "returns nil for a designation not in the index" do
    expect(code("ASME B9999-2026")).to be_nil
  end

  it "returns nil for a designation the grammar cannot read" do
    expect(code("ASME PTC 19.3-2020")).to be_nil
    expect(code("NISO RP-30-2020")).to be_nil
  end

  it "reads the data repo on its main branch" do
    expect(Relaton::Asme::ENDPOINT)
      .to eq "https://raw.githubusercontent.com/relaton/relaton-data-asme/main/"
  end

  it "raises Relaton::RequestError when the data repo cannot be reached" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Asme::ENDPOINT}}o).to_raise SocketError
    expect { code("ASME B18.3-2012") }.to raise_error Relaton::RequestError
  end

  it "raises Relaton::RequestError on a server error" do
    stub_request(:get, %r{\A#{Regexp.escape Relaton::Asme::ENDPOINT}}o).to_return status: 500
    expect { code("ASME B18.3-2012") }.to raise_error Relaton::RequestError, /500/
  end
end
