describe Relaton::Asme::Designation do
  # Every example reads `fixtures/catalogue/page-1.json`: five real catalogue
  # products covering the shapes — multi-edition, BPVC, joint CSA, Spanish.
  let(:products) do
    JSON.parse(File.read("fixtures/catalogue/page-1.json"))["results"]
  end
  def group_for(code)
    products.find { |p| p["ParentProductCode"] == code }["WebsiteProductGrouping"]
  end

  it "names one edition with the publisher token and the year" do
    des = described_class.for("B73.1", "2026")
    expect(des.printed).to eq "ASME B73.1-2026"
    expect(des.to_s).to eq "ASME B73.1-2026"
    expect(des.docid_type).to eq "ASME"
    expect(des.year).to eq "2026"
  end

  it "reads the co-published face of a joint code as the primary designator" do
    expect(described_class.primary_of(group_for("A112.19.1_CSA_B45.2")))
      .to eq "A112.19.1/CSA B45.2"
  end

  it "keeps the ASME prefix a designator already carries" do
    des = described_class.for("ASME A17.1/CSA B44", "2019")
    expect(des.printed).to eq "ASME A17.1/CSA B44-2019"
  end

  it "does not print the year twice" do
    expect(described_class.for("ASME B73.1-2026", "2026").printed).to eq "ASME B73.1-2026"
  end

  it "parses the designation with Pubid::Asme and renders the canonical form" do
    des = described_class.for("Y14.5 (SPANISH)", "2009")
    expect(des.pubid).to be_a Pubid::Asme::Identifiers::Standard
    expect(des.canonical).to eq "ASME Y14.5-2009 (SPANISH)"
    expect(des.year).to eq "2009"
  end

  it "types the BPVC and Y14.5 families" do
    expect(described_class.for("BPVC.II.D.C", "2025").doctype)
      .to eq "boiler-and-pressure-vessel-code"
    expect(described_class.for("BPVC.CC.BPV", "2025").doctype).to eq "code-case"
    expect(described_class.for("Y14.5", "2018").doctype).to eq "y14.5-series"
    expect(described_class.for("B73.1", "2026").doctype).to eq "standard"
  end

  it "answers no primary designator for a product with none" do
    expect(described_class.primary_of({ "FullDesignator" => [] })).to be_nil
  end

  # `STP-NU-098` used to be this suite's "cannot read" example until pubid's
  # ASME wave (pubid#916) read it, and `A17 INTERPS` until the residual-faces
  # wave (pubid#947) read the interpretations sheet. The unreadable example is
  # now the special-notice product, which names no designation at all.
  it "keeps a designation the grammar cannot read as data" do
    des = described_class.for("A18.1 Special Notice", "2005")
    expect(des.pubid).to be_nil
    expect(des.canonical).to eq des.printed
  end
end
