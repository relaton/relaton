describe Relaton::Nema::Bibliography do
  # Every example searches the offline `fixtures/index-v2.yaml`, seeded by
  # spec/nema/support/webmock.rb, and reads documents from `fixtures/data/`.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Nema::ENDPOINT}data/}o).to_return do |req|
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

  context "a NEMA reference" do
    it "returns the record for the designation as the store prints it" do
      item = described_class.get "NEMA MG 10070-2026"

      expect(item).to be_a Relaton::Nema::ItemData
      expect(item.docidentifier.first.content).to eq "NEMA MG 10070-2026"
      expect(item.docidentifier.first.type).to eq "NEMA"
      expect(item.fetched).to eq Date.today.to_s
    end

    it "returns the record for the store's space form" do
      expect(code("ANSI NEMA MW 01000-2025")).to eq "ANSI NEMA MW 01000-2025"
    end

    it "returns the record for a joint ANSI/NEMA designation" do
      expect(code("ANSI/NEMA FI 3-2004")).to eq "ANSI/NEMA FI 3-2004"
    end

    it "matches an undated reference to its edition" do
      expect(code("NEMA MG 10070")).to eq "NEMA MG 10070-2026"
    end

    it "accepts a parsed pubid without mutating it" do
      pubid = Pubid::Nema.parse "NEMA MG 10070"

      expect(code(pubid)).to eq "NEMA MG 10070-2026"
      expect(pubid.year).to be_nil
    end

    it "returns nil for a NEMA designation not in the index" do
      expect(code("NEMA MG 99999-2020")).to be_nil
    end
  end

  it "returns nil for an identifier it cannot read" do
    expect(code("NTCIP 2304:2002")).to be_nil
  end

  it "reads the data repo on its main branch" do
    expect(Relaton::Nema::ENDPOINT)
      .to eq "https://raw.githubusercontent.com/relaton/relaton-data-nema/main/"
  end

  it "raises Relaton::RequestError when the data repo cannot be reached" do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Nema::ENDPOINT}}o).to_raise SocketError
    expect { code("NEMA MG 10070") }.to raise_error Relaton::RequestError
  end

  it "raises Relaton::RequestError on a server error" do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Nema::ENDPOINT}}o)
      .to_return status: 500
    expect { code("NEMA MG 10070") }.to raise_error Relaton::RequestError, /500/
  end
end
