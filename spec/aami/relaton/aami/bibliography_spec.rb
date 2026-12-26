describe Relaton::Aami::Bibliography do
  # The documents a search reads come from `fixtures/data/`, off the offline
  # index `spec/aami/support/webmock.rb` seeds.
  before do
    stub_request(:get,
                 %r{\A#{Regexp.escape Relaton::Aami::ENDPOINT}data/}o).to_return do |req|
      file = File.join("fixtures", "data", File.basename(req.uri.path))
      File.exist?(file) ? { status: 200, body: File.read(file) } : { status: 404 }
    end
  end

  def code(ref, year = nil)
    described_class.get(ref, year)&.docidentifier&.first&.content
  end

  it "returns nil for a designation not in the index" do
    skip "Pubid::Aami has not landed yet (relaton/relaton#951)" unless defined?(::Pubid::Aami)

    expect(code("AAMI TIR99:2019")).to be_nil
  end

  it "returns nil for a designation the grammar cannot read" do
    skip "Pubid::Aami has not landed yet (relaton/relaton#951)" unless defined?(::Pubid::Aami)

    expect(code("NISO RP-30-2020")).to be_nil
  end

  it "answers the newest edition for an undated reference" do
    skip "Pubid::Aami has not landed yet (relaton/relaton#951)" unless defined?(::Pubid::Aami)

    expect(code("AAMI TIR97")).to eq "AAMI TIR97:2019"
  end

  it "stamps the fetch date on the document it reads" do
    skip "Pubid::Aami has not landed yet (relaton/relaton#951)" unless defined?(::Pubid::Aami)

    expect(described_class.get("AAMI TIR97:2019").fetched).to eq Date.today.to_s
  end

  it "reads the data repo on its main branch" do
    expect(Relaton::Aami::ENDPOINT)
      .to eq "https://raw.githubusercontent.com/relaton/relaton-data-aami/main/"
  end

  it "raises Relaton::RequestError when the data repo cannot be reached" do
    skip "Pubid::Aami has not landed yet (relaton/relaton#951)" unless defined?(::Pubid::Aami)

    stub_request(:get, %r{\A#{Regexp.escape Relaton::Aami::ENDPOINT}}o).to_raise SocketError
    expect { code("AAMI TIR97:2019") }.to raise_error Relaton::RequestError
  end
end
