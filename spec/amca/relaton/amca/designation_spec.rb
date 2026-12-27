describe Relaton::Amca::Designation do
  it "splits a page heading into its designation and title" do
    designation, title = described_class.heading(
      "ANSI/AMCA Standard 208-18  | Calculation of the Fan Energy Index",
    )
    expect(designation).to eq "ANSI/AMCA Standard 208-18"
    expect(title).to eq "Calculation of the Fan Energy Index"
  end

  it "answers an empty title for a heading that states none" do
    expect(described_class.heading("AMCA Standard 803-26")).to eq ["AMCA Standard 803-26", ""]
  end

  it "parses an ANSI-approved standard and a publication apart" do
    expect(described_class.for("ANSI/AMCA Standard 208-18").pubid)
      .to be_a Pubid::Amca::Identifiers::Standard
    expect(described_class.for("AMCA Publication 200-95 (R2011)").pubid)
      .to be_a Pubid::Amca::Identifiers::Publication
  end

  it "types a publication and a standard" do
    expect(described_class.for("AMCA Publication 11-25").doctype).to eq "publication"
    expect(described_class.for("AMCA Standard 803-26").doctype).to eq "standard"
    expect(described_class.for("ANSI/AMCA Standard 99-25").doctype).to eq "standard"
  end

  it "expands the two-digit edition year to four digits" do
    expect(described_class.for("ANSI/AMCA Standard 208-18").year).to eq "2018"
    expect(described_class.for("AMCA Publication 200-95 (R2011)").year).to eq "1995"
    expect(described_class.for("AMCA Standard 803-26").year).to eq "2026"
  end

  it "stages a reaffirmed publication as reaffirmed" do
    des = described_class.for("AMCA Publication 200-95 (R2011)")
    expect(des.reaffirmation_year).to eq "2011"
    expect(des.stage).to eq "reaffirmed"
    expect(described_class.for("AMCA Standard 803-26").stage).to eq "published"
  end

  # `AMCA CR-1` — the certified rating series — has no grammar rule; the
  # record keeps the page's printed form and stays out of the index.
  it "keeps a designation the grammar cannot read as data" do
    des = described_class.for("AMCA CR-1")
    expect(des.pubid).to be_nil
    expect(des.canonical).to eq "AMCA CR-1"
    expect(des.doctype).to eq "standard"
  end

  it "prints the designation as its docidentifier type" do
    expect(described_class.for("AMCA Standard 803-26").docid_type).to eq "AMCA"
  end
end
