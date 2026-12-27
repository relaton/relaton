describe Relaton::Csa::Designation do
  it "parses the standard series with Pubid::Csa" do
    expect(described_class.parse("CSA A123.1:19").pubid).to be_a Pubid::Csa::Identifiers::Standard
    expect(described_class.parse("CSA C22.1-21").pubid).to be_a Pubid::Csa::Identifiers::Standard
  end

  it "reads either separator of the year" do
    expect(described_class.parse("CSA A123.1:19").canonical).to eq "CSA A123.1:19"
    expect(described_class.parse("CSA C22.1-21").canonical).to eq "CSA C22.1-21"
    expect(described_class.parse("CSA Z243.1-09 (R2019)").canonical)
      .to eq "CSA Z243.1-09 (R2019)"
  end

  it "types an adopted standard apart from a standard" do
    expect(described_class.parse("CAN/CSA-Z662").doctype).to eq "canadian-adopted"
    expect(described_class.parse("CSA A123.1:19").doctype).to eq "standard"
  end

  # `CSA SPE-100` (the SPE series) has no grammar rule; the record keeps the
  # printed form and stays out of the index.
  it "keeps a designation the grammar cannot read as data" do
    des = described_class.parse("CSA SPE-100")
    expect(des.pubid).to be_nil
    expect(des.canonical).to eq "CSA SPE-100"
    expect(des.doctype).to eq "standard"
  end

  it "prints the designation as its docidentifier type" do
    expect(described_class.parse("CSA A123.1:19").docid_type).to eq "CSA"
  end
end
