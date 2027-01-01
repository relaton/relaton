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

  # The DOI-slug residuals of relaton-data-astm#1: the deposit encodes the
  # designation in its DOI suffix, and from_doi decodes the printed face the
  # grammar reads (the same folds Pubid::Astm::Identifier.preparse applies to
  # the legacy strings).
  {
    "10.1520/a441a441m-85" => "ASTM A441/A441M-85",
    "10.1520/a680a680m-81e1" => "ASTM A680/A680M-81E1",
    "10.1520/a840a840m-91r96e1" => "ASTM A840/A840M-91R96E1",
    "10.1520/a0199_a0199" => "ASTM A0199/A0199M",
    "10.1520/isoastm51026-15" => "ASTM ISO/ASTM 51026-15",
    "10.1520/isoastm51310-04r12" => "ASTM ISO/ASTM 51310-04R12",
    "10.1520/ansiastmiso55000-24" => "ASTM ANSI/ASTM/ISO 55000-24",
    "10.1520/naceastmg0031-12" => "ASTM NACE/ASTM G0031-12",
    "10.1520/naceastmg0031-72r04" => "ASTM NACE/ASTM G0031-72R04",
    "10.1520/iec_astm62885.6-18" => "ASTM IEC/ASTM 62885-6-18",
    "10.1520/10.1520/iec_astm62885.6-18" => "ASTM IEC/ASTM 62885-6-18",
    "10.1520/a0695-90b95e01" => "ASTM A0695-90B(1995)E01",
    "10.1520/b0567-98r09a" => "ASTM B0567-98(2009A)",
  }.each do |doi, printed|
    it "decodes #{doi} to the printed #{printed}" do
      des = described_class.from_doi(doi)
      expect(des.printed).to eq printed
      expect(des.pubid).not_to be_nil
      expect(des.pubid.to_s).to eq Pubid::Astm::Identifier.parse(printed).to_s
    end
  end

  it "reads the ASTM R-series designation off its clean DOI suffix" do
    expect(described_class.from_doi("10.1520/r0028").printed).to eq "ASTM R0028"
    expect(described_class.from_doi("10.1520/r0143").printed).to eq "ASTM R0143"
  end

  it "skips a ballot duplicate DOI and an e-book chapter DOI" do
    expect(described_class.from_doi("10.1520/e0255-07r14-e010114")).to be_nil
    expect(described_class.from_doi("10.1520/e1361-02r14e01-e010114")).to be_nil
    expect(described_class.from_doi("10.1520/mnlds67d2016fm")).to be_nil
  end

  # `ASTM D6973-14R24` — the reaffirmed deposit — used to be this suite's
  # "cannot read" example; pubid's grammar reads the glued reaffirmation now
  # (pubid#946), so every shape the six fixture deposits carry reads. The
  # unreadable example is a designation the grammar does not know: a suffix
  # that names no ASTM designation shape at all.
  it "keeps a designation the grammar cannot read as data, not as a failure" do
    des = described_class.from_doi("10.1520/xyzzy-99")
    expect(des.pubid).to be_nil
    expect(des.printed).to eq "ASTM XYZZY-99"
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
