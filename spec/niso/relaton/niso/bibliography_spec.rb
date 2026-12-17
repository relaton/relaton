describe Relaton::Niso::Bibliography do
  # Every example searches the offline `fixtures/index-v2.yaml`, seeded by
  # spec/niso/support/webmock.rb, and reads documents from `fixtures/data/`.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Niso::ENDPOINT}data/}o).to_return do |req|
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

  context "a NISO reference" do
    it "returns the newest edition for an undated reference" do
      expect(code("NISO RP-30")).to eq "NISO RP-30-2023"
      expect(code("NISO RP-8")).to eq "NISO RP-8-2026"
    end

    it "returns the edition of a dated reference" do
      expect(code("NISO RP-30-2020")).to eq "NISO RP-30-2020"
    end

    it "takes the year as an argument" do
      expect(code("NISO RP-30", "2020")).to eq "NISO RP-30-2020"
    end

    it "reads the year-first series and preserves its print order" do
      item = described_class.get "NISO RP-2005-02"
      expect(item.docidentifier.first.content).to eq "NISO RP-2005-02"
      expect(item.fetched).to eq Date.today.to_s
    end

    it "reads a record whose title omits the RP number" do
      expect(code("NISO RP-40-2021")).to eq "NISO RP-40-2021"
    end

    it "accepts a parsed pubid" do
      pubid = Pubid::Niso.parse "NISO RP-30"
      expect(code(pubid, "2020")).to eq "NISO RP-30-2020"
      expect(pubid.date).to be_nil
    end

    it "returns nil for a NISO designation not in the index" do
      expect(code("NISO RP-99-2020")).to be_nil
      expect(code("NISO TR-06-2017")).to be_nil
    end
  end

  context "a joint ANSI/NISO designation" do
    it "returns the record for the printed designation" do
      item = described_class.get "ANSI/NISO Z39.88-2004 (R2010)"
      expect(item).to be_a Relaton::Niso::ItemData
      expect(item.docidentifier.first.content)
        .to eq "ANSI/NISO Z39.88-2004 (R2010)"
      expect(item.docidentifier.first.type).to eq "ANSI/NISO"
    end

    it "returns the record for the co-publisher's parsed ANSI pubid" do
      pubid = Pubid::Ansi.parse "ANSI/NISO Z39.88-2004 (R2010)"
      expect(described_class.get(pubid)
        .docidentifier.first.content)
        .to eq "ANSI/NISO Z39.88-2004 (R2010)"
    end

    it "matches an undated reference to the affirmed edition" do
      expect(code("ANSI/NISO Z39.88-2004"))
        .to eq "ANSI/NISO Z39.88-2004 (R2010)"
    end

    it "keeps the co-publishers of the printed designation" do
      expect(code("ANSI/NISO/LBC Z39.78-2000 (R2018)"))
        .to eq "ANSI/NISO/LBC Z39.78-2000 (R2018)"
    end

    it "returns a part designation" do
      expect(code("ANSI/NISO Z39.83-2-2012"))
        .to eq "ANSI/NISO Z39.83-2-2012"
    end

    it "returns nil for an ANSI/NISO designation not in the index" do
      expect(code("ANSI/NISO Z39.999-2020")).to be_nil
    end
  end

  it "returns nil for an identifier it cannot read" do
    expect(code("NISO SP-30-2020")).to be_nil
    expect(code("ANSI/IEEE 528")).to be_nil
  end

  it "raises Relaton::RequestError when the data repo cannot be reached" do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Niso::ENDPOINT}}o).to_raise SocketError
    expect { code("NISO RP-30") }.to raise_error Relaton::RequestError
  end

  it "raises Relaton::RequestError on a server error" do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Niso::ENDPOINT}}o)
      .to_return status: 500
    expect { code("NISO RP-30") }.to raise_error Relaton::RequestError, /500/
  end
end
