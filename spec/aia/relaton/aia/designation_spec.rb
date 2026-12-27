describe Relaton::Aia::Designation do
  it "joins a mailing row's designation and its revision" do
    des = described_class.for("NAS1032", "8")
    expect(des.printed).to eq "NAS1032 Rev 8"
    expect(des.pubid).to be_a Pubid::Aia::Identifiers::PartStandard
    expect(des.canonical).to eq pubid_render("NAS1032 Rev 8")
  end

  it "leaves a row with no revision as the mailing prints it" do
    expect(described_class.for("NAS1032", nil).printed).to eq "NAS1032"
    expect(described_class.for("NAS1032", "").printed).to eq "NAS1032"
  end

  it "reads the military standard series apart from the part standards" do
    expect(described_class.for("MS24665", nil).pubid).to be_a Pubid::Aia::Identifiers::MilitaryStandard
    expect(described_class.for("MS24665", nil).doctype).to eq "military-standard"
    expect(described_class.for("NAS1032", "8").doctype).to eq "standard"
  end

  it "reads a designation range the mailing lists as one" do
    expect(described_class.for("NAS1121-NAS1128", "15").pubid)
      .to be_a Pubid::Aia::Identifiers::PartStandard
  end

  it "reads a part standard that carries a style suffix" do
    expect(described_class.for("NASM45938/3", "2").pubid)
      .to be_a Pubid::Aia::Identifiers::PartStandard
  end

  # An amendment-shaped designation has no grammar rule; the record keeps the
  # mailing's printed form and stays out of the index.
  it "keeps a designation the grammar cannot read as data" do
    des = described_class.for("NAS99999X", "1")
    expect(des.pubid).to be_nil
    expect(des.canonical).to eq des.printed
    expect(des.doctype).to eq "standard"
  end

  it "prints the designation as its docidentifier type" do
    expect(described_class.for("NAS1032", "8").docid_type).to eq "AIA"
  end

  # The canonical form is whatever `Pubid::Aia` renders.
  def pubid_render(text)
    Pubid::Aia::Identifier.parse(text).to_s
  end
end
