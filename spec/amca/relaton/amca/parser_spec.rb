describe Relaton::Amca::Parser do
  def parse(entry)
    described_class.parse(entry)
  end

  let(:entry) do
    { "designation" => "ANSI/AMCA Standard 208-18",
      "title" => "Calculation of the Fan Energy Index",
      "url" => "https://www.amca.org/publish/publications-and-standards/amca-standards/" \
               "ansi/amca-standard-208-18-calculation-of-the-fan-energy-index.html" }
  end

  it "maps a document page: designation, title, date, doctype and publisher" do
    item = parse(entry)
    expect(item.docidentifier.first.content).to eq "ANSI/AMCA Standard 208-18"
    expect(item.docidentifier.first.type).to eq "AMCA"
    expect(item.docidentifier.first.primary).to be true
    expect(item.title.first.content).to eq "Calculation of the Fan Energy Index"
    expect(item.date.map { |d| [d.type, d.at.to_s] }).to eq [["published", "2018"]]
    expect(item.status.stage.content).to eq "published"
    expect(item.ext.doctype.content).to eq "standard"
    expect(item.ext.flavor).to eq "amca"
    expect(item.source.first.content).to eq entry["url"]
    expect(item.contributor.first.organization.name.first.content)
      .to eq "Air Movement and Control Association International, Inc."
  end

  it "maps a reaffirmed publication: doctype publication, stage reaffirmed" do
    item = parse("designation" => "AMCA Publication 200-95 (R2011)",
                 "title" => "Air Systems",
                 "url" => "https://www.amca.org/publish/publications-and-standards/" \
                          "amca-publications/publication-200-95-(r2011)-air-systems.html")
    expect(item.docidentifier.first.content).to eq "AMCA Publication 200-95 (R2011)"
    expect(item.date.map { |d| [d.type, d.at.to_s] }).to eq [["published", "1995"]]
    expect(item.ext.doctype.content).to eq "publication"
    expect(item.status.stage.content).to eq "reaffirmed"
  end

  it "holds no abstract and stamps no fetch date" do
    item = parse(entry)
    expect(item.abstract).to be_empty
    expect(item.fetched).to be_nil
  end
end
