describe Relaton::Nema::Designation do
  it "reads the store's space form as a NEMA identifier" do
    code = described_class.new "ANSI NEMA MW 01000-2025"

    expect(code.printed).to eq "ANSI NEMA MW 01000-2025"
    expect(code.docid_type).to eq "NEMA"
    expect(code.pubid).to be_a Pubid::Nema::Identifiers::Standard
    expect(code.pubid.series).to eq "MW"
    expect(code.pubid.year).to eq "2025"
    expect(code.pubid.copublishers.map(&:to_s)).to eq ["ANSI"]
  end

  it "reads a bare NEMA designation" do
    code = described_class.new "NEMA MG 10070-2026"

    expect(code.pubid.to_s).to eq "NEMA MG 10070-2026"
    expect(code.pubid.series).to eq "MG"
  end

  it "reads a joint ANSI/NEMA designation with its affirmation mark" do
    code = described_class.new "ANSI/NEMA C78.377-2017 (R2024)"

    expect(code.pubid.to_s).to eq "ANSI/NEMA C78.377-2017 (R2024)"
    expect(code.pubid.affirmation_kind).to eq "R"
    expect(code.pubid.affirmation_year).to eq "2024"
  end

  it "reads a co-published ANSI/ASHRAE/NEMA designation" do
    code = described_class.new "ANSI/ASHRAE/NEMA Standard 201-2016 (RA2020)"

    expect(code.pubid).to be_a Pubid::Nema::Identifiers::Standard
    expect(code.pubid.copublishers.map(&:to_s)).to eq %w[ANSI ASHRAE]
    expect(code.pubid.year).to eq "2016"
  end

  it "answers nil for a designation the grammar cannot read" do
    code = described_class.new "NTCIP 2304:2002"

    expect(code.pubid).to be_nil
    expect(code.printed).to eq "NTCIP 2304:2002"
  end
end
