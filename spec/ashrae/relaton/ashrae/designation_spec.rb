describe Relaton::Ashrae::Designation do
  it "parses each series with Pubid::Ashrae" do
    expect(described_class.parse("ASHRAE 62.1-2022").pubid).to be_a Pubid::Ashrae::Identifiers::Standard
    expect(described_class.parse("ASHRAE Guideline 36-2018").pubid)
      .to be_a Pubid::Ashrae::Identifiers::Guideline
  end

  it "renders the canonical form the index row keys on" do
    expect(described_class.parse("ASHRAE 62.1-2022").canonical)
      .to eq "ASHRAE Standard 62.1-2022"
    expect(described_class.parse("ANSI/ASHRAE Standard 62.1-2022").canonical)
      .to eq "ASHRAE Standard 62.1-2022"
  end

  it "names the document series the designation prints" do
    expect(described_class.parse("ASHRAE 62.1-2022").doctype).to eq "standard"
    expect(described_class.parse("ASHRAE Guideline 36-2018").doctype).to eq "guideline"
  end

  it "stages a reaffirmed edition as reaffirmed" do
    des = described_class.parse("ASHRAE Standard 62.1-2022 (RA2024)")
    expect(des.stage).to eq "reaffirmed"
    expect(described_class.parse("ASHRAE 62.1-2022").stage).to eq "published"
  end

  # `ASHRAE 62.1-2022 addendum a` and `ASHRAE 1581-RP` are forms the grammar has
  # no rule for: the record keeps the printed form and stays out of the index.
  it "keeps a designation the grammar cannot read as data" do
    des = described_class.parse("ASHRAE 62.1-2022 addendum a")
    expect(des.pubid).to be_nil
    expect(des.canonical).to eq "ASHRAE 62.1-2022 addendum a"
    expect(des.doctype).to eq "standard"
    expect(described_class.parse("ASHRAE 1581-RP").pubid).to be_nil
  end

  it "prints the designation as its docidentifier type" do
    expect(described_class.parse("ASHRAE 62.1-2022").docid_type).to eq "ASHRAE"
  end
end
