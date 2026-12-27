describe Relaton::AsdStan::Designation do
  it "keeps the designations the programme sites print" do
    expect(described_class.for("S1000D").printed).to eq "S1000D"
    expect(described_class.for("ASD-STE100").printed).to eq "ASD-STE100"
    expect(described_class.for("SX000i").printed).to eq "SX000i"
  end

  it "joins the Safety Management System token the page prints with a space" do
    des = described_class.for("SM 0001 Issue C")
    expect(des.printed).to eq "SM-0001 Issue C"
    expect(des.canonical).to eq "SM-0001 Issue C"
    expect(des.pubid).to be_a Pubid::AsdStan::Identifiers::SafetyManagementStandard
  end

  it "reads the supplement's token" do
    expect(described_class.for("SM 0001.01").canonical).to eq "SM-0001.01"
  end

  it "types each programme with its own doctype" do
    expect(described_class.for("S1000D").doctype).to eq "ips-specification"
    expect(described_class.for("ASD-STE100").doctype).to eq "simplified-technical-english"
    expect(described_class.for("SM 0001 Issue C").doctype).to eq "safety-management-standard"
    expect(described_class.for("ASD-STAN EN 9100:2018").doctype).to eq "european-standard"
    expect(described_class.for("ASD-STAN TR 100").doctype).to eq "technical-report"
  end

  it "stages a proposed European standard as a draft" do
    expect(described_class.for("ASD-STAN prEN 9100:2018").stage).to eq "draft"
    expect(described_class.for("ASD-STAN prEN 9100:2018").doctype).to eq "european-standard"
    expect(described_class.for("S1000D").stage).to eq "published"
  end

  # A checklist's name is its designation and has no grammar rule: it used to
  # be stored unindexed, and the record keeps the page's printed form.
  it "keeps a designation the grammar cannot read as data" do
    des = described_class.for("ASD S Series Checklist S1000D (V.1.0)")
    expect(des.pubid).to be_nil
    expect(des.canonical).to eq des.printed
    expect(des.doctype).to eq "standard"
  end

  it "prints the designation as its docidentifier type" do
    expect(described_class.for("S1000D").docid_type).to eq "ASD-STAN"
  end
end
