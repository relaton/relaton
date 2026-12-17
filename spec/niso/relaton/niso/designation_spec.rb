describe Relaton::Niso::Designation do
  def designation(doi, title = nil)
    described_class.from_parts(doi, title)
  end

  it "reads a number-first NISO RP DOI" do
    d = designation("10.3789/niso-rp-30-2020")
    expect(d.printed).to eq "NISO RP-30-2020"
    expect(d.docid_type).to eq "NISO"
    expect(d.pubid).to be_a Pubid::Niso::Identifiers::Rp
  end

  it "reads a year-first NISO RP DOI" do
    d = designation("10.3789/niso-rp-2005-02")
    expect(d.printed).to eq "NISO RP-2005-02"
    expect(d.pubid.year_first).to eq true
    expect(d.pubid.to_s).to eq "NISO RP-2005-02"
  end

  it "reads a NISO TR DOI" do
    d = designation("10.3789/niso-tr-06-2017")
    expect(d.printed).to eq "NISO TR-06-2017"
    expect(d.pubid).to be_a Pubid::Niso::Identifiers::Tr
  end

  it "takes the NISO series from the DOI when the title omits it" do
    d = designation("10.3789/niso-rp-40-2021",
                    "NISO JATS4R Software Citations v1.0")
    expect(d.printed).to eq "NISO RP-40-2021"
    expect(d.pubid).to be_a Pubid::Niso::Identifiers::Rp
  end

  it "reads a joint ANSI/NISO designation from the title, with co-publishers" do
    d = designation(
      "10.3789/ansi.niso.z39.78-2000r2018",
      "ANSI/NISO/LBC Z39.78-2000 (R2018), Library Binding",
    )
    expect(d.printed).to eq "ANSI/NISO/LBC Z39.78-2000 (R2018)"
    expect(d.docid_type).to eq "ANSI/NISO"
    expect(d.pubid).to be_a Pubid::Ansi::Identifiers::Standard
    expect(d.pubid.copublishers.map(&:to_s)).to eq %w[NISO LBC]
  end

  it "reads an affirmation mark and a part in a joint designation" do
    d = designation(
      "10.3789/ansi.niso.z39.23-1997s2015",
      "ANSI/NISO Z39.23-1997 (S2015), Standard Technical Report Number Format",
    )
    expect(d.printed).to eq "ANSI/NISO Z39.23-1997 (S2015)"
    expect(d.pubid.affirmation_kind).to eq "S"
    expect(d.pubid.affirmation_year).to eq "2015"

    part = designation("10.3789/ansi.niso.z39.83-2-2012",
                       "ANSI/NISO Z39.83-2-2012, NISO Circulation Interchange")
    expect(part.printed).to eq "ANSI/NISO Z39.83-2-2012"
    expect(part.pubid.part).to eq "2"
  end

  it "rejects a DOI outside the NISO prefix" do
    expect(designation("10.4271/j3016_202104")).to be_nil
  end

  it "gives no designation for a suffix it does not read" do
    expect(designation("10.3789/unknown-1-2020")).to be_nil
  end
end
