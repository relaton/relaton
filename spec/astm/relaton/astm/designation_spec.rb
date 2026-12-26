describe Relaton::Astm::Designation do
  # Every example reads `fixtures/crossref/page-1.json`: six real ASTM deposits,
  # chosen to carry each shape the designation takes.
  let(:works) { JSON.parse(File.read("fixtures/crossref/page-1.json"))["message"]["items"] }
  def work_for(doi)
    works.find { |work| work["DOI"] == doi }
  end

  it "reads the designation off the DOI suffix" do
    des = described_class.from_work work_for("10.1520/f0136-11")
    expect(des.printed).to eq "ASTM F0136-11"
    expect(des.to_s).to eq "ASTM F0136-11"
    expect(des.docid_type).to eq "ASTM"
  end

  it "reads the slash of a dual designation out of the deposit's underscore" do
    des = described_class.from_work work_for("10.1520/e2076_e2076m-10")
    expect(des.printed).to eq "ASTM E2076/E2076M-10"
  end

  it "reads a reaffirmed designation" do
    des = described_class.from_work work_for("10.1520/d6973-14r24")
    expect(des.printed).to eq "ASTM D6973-14R24"
    expect(des.reaffirmed?).to be true
    expect(des.stage).to eq "reaffirmed"
  end

  it "answers no designation for a DOI of another publisher" do
    expect(described_class.from_doi("10.4271/j3016_202104")).to be_nil
    expect(described_class.from_doi(nil)).to be_nil
  end

  # `ASTM D6973-14R24` — the reaffirmed deposit — used to be this suite's
  # "cannot read" example; pubid's grammar reads the glued reaffirmation now
  # (pubid#946), so every shape the six fixture deposits carry reads. The
  # unreadable example is a real deposit whose designation is no designation
  # shape at all: the joint DOI that leaked into the designation field of
  # relaton-data-astm's Crossref crawl.
  it "keeps a designation the grammar cannot read as data, not as a failure" do
    des = described_class.from_doi("10.1520/10.1520/iec/astm62885.6-18")
    expect(des.pubid).to be_nil
    expect(des.printed).to eq "ASTM 10.1520/IEC/ASTM62885.6-18"
    expect(des.to_s).to eq des.printed
  end

  it "parses the designation with Pubid::Astm where the grammar reads it" do
    des = described_class.from_work work_for("10.1520/f0136-11")
    expect(des.pubid).to be_a Pubid::Astm::Identifiers::Standard
    expect(des.pubid.to_s).to eq "ASTM F0136-11"
  end

  it "takes the edition year from the grammar, and from the printed form without one" do
    expect(described_class.from_work(work_for("10.1520/f0136-11")).year).to eq "2011"
    expect(described_class.from_work(work_for("10.1520/d6973-14r24")).year).to eq "2014"
    expect(described_class.from_work(work_for("10.1520/d7225-13r19e01")).year).to eq "2013"
  end
end
