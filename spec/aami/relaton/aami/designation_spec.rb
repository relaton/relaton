describe Relaton::Aami::Designation do
  # Every example reads `fixtures/crossref/page-1.json`: six real AAMI deposits
  # covering the shapes — a TIR, an adoption of an ISO standard, an IEC TIR, a
  # joint ANSI/AAMI/UL code, a consensus report, a reaffirmed edition — and one
  # of the guides AAMI sells beside them.
  let(:works) { JSON.parse(File.read("fixtures/crossref/page-1.json"))["message"]["items"] }
  def work_for(doi)
    works.find { |work| work["DOI"] == doi }
  end

  it "reads the designation off the front of the deposit's title" do
    des = described_class.from_work work_for("10.2345/9781570207259")
    expect(des.printed).to eq "AAMI TIR97:2019"
    expect(des.to_s).to eq "AAMI TIR97:2019"
    expect(des.docid_type).to eq "AAMI"
  end

  it "keeps the co-publishers of an adoption whole" do
    expect(described_class.from_work(work_for("10.2345/9781570207280")).printed)
      .to eq "ANSI/AAMI/ISO 14117:2019"
    expect(described_class.from_work(work_for("10.2345/9781570208461")).printed)
      .to eq "ANSI/AAMI/UL 2800-1-3:2022"
  end

  it "answers no designation for a guide, which is not this dataset's document" do
    expect(described_class.from_work(work_for("10.2345/9781570208096"))).to be_nil
    expect(described_class.from_title("")).to be_nil
    expect(described_class.from_title("; a title with no designation")).to be_nil
  end

  it "takes the edition year off the designation, never a reaffirmation's" do
    expect(described_class.from_work(work_for("10.2345/9781570207259")).year).to eq "2019"
    expect(described_class.from_work(work_for("10.2345/9781570204364")).year).to eq "2012"
  end

  it "states the stage a designation carries" do
    reaffirmed = described_class.from_work work_for("10.2345/9781570204364")
    expect(reaffirmed.reaffirmation_year).to eq "2017"
    expect(reaffirmed.stage).to eq "reaffirmed"
    expect(described_class.from_work(work_for("10.2345/9781570207259")).stage)
      .to eq "published"
  end

  it "types the document series the designation names" do
    expect(described_class.from_work(work_for("10.2345/9781570207259")).doctype)
      .to eq "technical-information-report"
    expect(described_class.from_work(work_for("10.2345/9781570207334")).doctype)
      .to eq "consensus-report"
    expect(described_class.from_work(work_for("10.2345/9781570207280")).doctype)
      .to eq "standard"
  end

  describe "#pubid" do
    it "is nil while Pubid::Aami is absent, and says so once" do
      skip "Pubid::Aami has landed; this example documents the gap it closed" if defined?(::Pubid::Aami)

      expect(described_class.from_work(work_for("10.2345/9781570207259")).pubid).to be_nil
    end

    it "parses the printed designation when the grammar is available" do
      skip "Pubid::Aami has not landed yet (relaton/relaton#951)" unless defined?(::Pubid::Aami)

      des = described_class.from_work work_for("10.2345/9781570207259")
      expect(des.pubid).to be_a ::Pubid::Aami::Identifier
    end
  end
end
