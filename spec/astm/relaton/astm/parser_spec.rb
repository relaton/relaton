describe Relaton::Astm::Parser do
  let(:works) { JSON.parse(File.read("fixtures/crossref/page-1.json"))["message"]["items"] }
  def parse(doi)
    described_class.parse works.find { |work| work["DOI"] == doi }
  end

  it "maps a deposit onto the flavor's model" do
    item = parse "10.1520/f0136-11"
    expect(item).to be_a Relaton::Astm::ItemData
    expect(item.docidentifier.map { |d| [d.type, d.content] })
      .to eq [["ASTM", "ASTM F0136-11"], ["DOI", "10.1520/f0136-11"]]
    expect(item.docidentifier.first.primary).to be true
  end

  it "takes the document class from the title's head" do
    expect(parse("10.1520/d7225-13r19e01").ext.doctype.content).to eq "guide"
    expect(parse("10.1520/f0136-11").ext.doctype.content).to eq "standard"
    expect(parse("10.1520/f0136-11").ext.flavor).to eq "astm"
  end

  it "dates the edition by the designation, keeping the deposit's approval date" do
    dates = parse("10.1520/d6973-14r24").date
    expect(dates.map { |d| [d.type, d.at.to_s] }).to include ["published", "2014"]
    expect(dates.map(&:type)).to include "approved"
  end

  it "states the publisher once, with its abbreviation and URI" do
    publishers = parse("10.1520/f0136-11").contributor.select do |contrib|
      contrib.role.any? { |role| role.type == "publisher" }
    end
    expect(publishers.size).to eq 1
    org = publishers.first.organization
    expect(org.abbreviation.content).to eq "ASTM"
    expect(org.identifier.map { |i| [i.type, i.content] })
      .to eq [["uri", "https://www.astm.org/"]]
  end

  it "carries the stage a designation states" do
    expect(parse("10.1520/d6973-14r24").status.stage.content).to eq "reaffirmed"
    expect(parse("10.1520/f0136-11").status.stage.content).to eq "published"
  end

  it "states the language and the script of an English standard" do
    item = parse "10.1520/f0136-11"
    expect(item.language).to eq %w[en]
    expect(item.script).to eq %w[Latn]
  end

  it "copies no abstract and stamps no fetch date" do
    item = parse "10.1520/f0136-11"
    expect(item.abstract).to eq []
    expect(item.fetched).to be_nil
  end

  it "round-trips through YAML and XML" do
    item = parse "10.1520/f0136-11"
    expect(Relaton::Astm::Item.from_yaml(Relaton::Astm::Item.to_yaml(item))
      .docidentifier.first.content).to eq "ASTM F0136-11"
    xml = Relaton::Astm::Bibdata.to_xml item
    expect(Relaton::Astm::Item.from_xml(xml).docidentifier.first.content)
      .to eq "ASTM F0136-11"
  end
end
