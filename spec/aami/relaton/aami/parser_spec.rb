describe Relaton::Aami::Parser do
  let(:works) { JSON.parse(File.read("fixtures/crossref/page-1.json"))["message"]["items"] }
  def parse(doi)
    work = works.find { |item| item["DOI"] == doi }
    described_class.parse work, Relaton::Aami::Designation.from_work(work)
  end

  it "maps a deposit onto the flavor's model" do
    item = parse "10.2345/9781570207259"
    expect(item).to be_a Relaton::Aami::ItemData
    expect(item.docidentifier.map { |d| [d.type, d.content] })
      .to eq [["AAMI", "AAMI TIR97:2019"], ["DOI", "10.2345/9781570207259"],
              ["ISBN", "9781570207259"]]
    expect(item.docidentifier.first.primary).to be true
  end

  it "states the document as a standard, though the deposit types it a book" do
    expect(parse("10.2345/9781570207259").type).to eq "standard"
  end

  it "takes the document series into ext, with the flavor" do
    item = parse "10.2345/9781570207259"
    expect(item.ext.doctype.content).to eq "technical-information-report"
    expect(item.ext.flavor).to eq "aami"
    expect(parse("10.2345/9781570207334").ext.doctype.content).to eq "consensus-report"
  end

  it "keeps the deposit's publication date and states the designation's edition" do
    item = parse "10.2345/9781570207259"
    expect(item.date.map { |d| [d.type, d.at.to_s] })
      .to eq [["issued", "2019-09-27"], ["published", "2019-09-27"]]
    expect(item.edition.content).to eq "2019"
  end

  it "states the stage a designation carries" do
    expect(parse("10.2345/9781570204364").status.stage.content).to eq "reaffirmed"
    expect(parse("10.2345/9781570207259").status.stage.content).to eq "published"
  end

  it "states the publisher once, with its abbreviation and URI" do
    publishers = parse("10.2345/9781570207259").contributor.select do |contrib|
      contrib.role.any? { |role| role.type == "publisher" }
    end
    expect(publishers.size).to eq 1
    expect(publishers.first.organization.abbreviation.content).to eq "AAMI"
    expect(publishers.first.organization.identifier.map { |i| [i.type, i.content] })
      .to eq [["uri", "https://www.aami.org/"]]
  end

  it "drops the parts of a book deposit, which are its own internal structure" do
    # `…9781570207259.ch1` is that publication's front matter, not a related
    # document, and resolving it would cost a Crossref lookup per record.
    expect(parse("10.2345/9781570207259").relation).to eq []
  end

  it "copies no abstract and stamps no fetch date" do
    item = parse "10.2345/9781570207259"
    expect(item.abstract).to eq []
    expect(item.fetched).to be_nil
  end

  it "round-trips through YAML and XML" do
    item = parse "10.2345/9781570207259"
    expect(Relaton::Aami::Item.from_yaml(Relaton::Aami::Item.to_yaml(item))
      .docidentifier.first.content).to eq "AAMI TIR97:2019"
    xml = Relaton::Aami::Bibdata.to_xml item
    expect(Relaton::Aami::Item.from_xml(xml).docidentifier.first.content)
      .to eq "AAMI TIR97:2019"
  end
end
