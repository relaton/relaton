describe Relaton::Calconnect::Scraper do
  let(:errors) { {} }
  let(:scraper) { described_class.new(errors) }
  let(:hit) do
    {
      "slug" => "cc-18011-2018",
      "id" => "CC 18011:2018",
      "files" => [
        { "format" => "html", "url" => "/docs/cc-18011-2018.html" },
        { "format" => "rxl", "url" => "/docs/cc-18011-2018.rxl" },
      ],
    }
  end
  let(:rxl_url) { "https://standards.calconnect.org/docs/cc-18011-2018.rxl" }
  let(:agent) { instance_double Relaton::Core::HttpAgent }
  let(:rxl) do
    <<~XML
      <bibdata type="standard">
        <title language="en" type="main">Date and time — Explicit representation</title>
        <docidentifier type="CalConnect" primary="true">CC 18011:2018</docidentifier>
      </bibdata>
    XML
  end

  before { allow(Relaton::Core::HttpAgent).to receive(:new).and_return agent }

  it "#normalize_rxl rewrites technical-committee element and adds primary to CC/csd ids" do
    xml = <<~XML
      <bibdata>
        <docidentifier type="csd">x</docidentifier>
        <technical-committee>TC</technical-committee>
        <subdivision type="Technical committee"><name>X</name></subdivision>
      </bibdata>
    XML
    out = scraper.send(:normalize_rxl, xml)
    expect(out).to include "<committee>TC</committee>"
    expect(out).to include 'type="csd" primary="true"'
    expect(out).to include '<subdivision type="technical-committee">'
  end

  it "#parse_page downloads the RXL and parses it" do
    allow(agent).to receive(:get).with(rxl_url).and_return Relaton::Core::HttpPage.new(rxl)
    bib = scraper.parse_page(hit)
    expect(bib).to be_instance_of Relaton::Calconnect::ItemData
    expect(bib.docidentifier.first.content).to eq "CC 18011:2018"
  end

  it "#parse_page names the address and the status of an HTTP error" do
    allow(agent).to receive(:get).and_raise Relaton::Core::HttpError.new("404")
    expect { scraper.parse_page(hit) }
      .to raise_error Relaton::Calconnect::Error, "Failed to download RXL #{rxl_url}: HTTP 404"
  end

  context "when the catalogue gives the digest of the RXL" do
    before do
      hit["files"].last["sha256"] = Digest::SHA256.hexdigest(rxl)
    end

    it "#parse_page accepts the RXL with that digest" do
      allow(agent).to receive(:get).and_return Relaton::Core::HttpPage.new(rxl)
      expect(scraper.parse_page(hit).docidentifier.first.content)
        .to eq "CC 18011:2018"
    end

    it "#parse_page rejects an incomplete RXL" do
      allow(agent).to receive(:get)
        .and_return Relaton::Core::HttpPage.new(rxl[0, 150])
      expect { scraper.parse_page(hit) }
        .to raise_error Relaton::Calconnect::Error, /#{rxl_url}.*`sha256`/
    end
  end

  it "#parse_page raises an error when the entry has no RXL" do
    hit["files"].pop
    expect { scraper.parse_page(hit) }
      .to raise_error Relaton::Calconnect::Error, "No RXL file in the catalogue entry `cc-18011-2018`"
  end
end
