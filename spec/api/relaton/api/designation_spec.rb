describe Relaton::Api::Designation do
  # API prints its document type in the designation, and `Pubid::Api` reads each
  # series to a class of its own — so the doctype is a table over the parsed
  # type key, not a re-parse of the printed text.
  it "parses each series with Pubid::Api" do
    expect(described_class.parse("API SPEC 5L").pubid).to be_a Pubid::Api::Identifiers::Specification
    expect(described_class.parse("API RP 14C").pubid).to be_a Pubid::Api::Identifiers::RecommendedPractice
    expect(described_class.parse("API TR 1142").pubid).to be_a Pubid::Api::Identifiers::TechnicalReport
    expect(described_class.parse("API STD 650").pubid).to be_a Pubid::Api::Identifiers::Standard
  end

  it "names the document series the designation prints" do
    expect(described_class.parse("API SPEC 5L").doctype).to eq "standard"
    expect(described_class.parse("API STD 650").doctype).to eq "standard"
    expect(described_class.parse("API 5L").doctype).to eq "standard"
    expect(described_class.parse("API RP 14C").doctype).to eq "recommended-practice"
    expect(described_class.parse("API TR 1142").doctype).to eq "technical-report"
  end

  # `API Publ 4704` — the store's mixed-case PUBL spelling — used to be this
  # suite's "cannot read" example; pubid's API wave (pubid#912) reads it, so
  # the unreadable example is a type the grammar has no rule for.
  it "keeps a designation the grammar cannot read as data" do
    des = described_class.parse "API Document 4704"
    expect(des.pubid).to be_nil
    expect(des.doctype).to eq "standard"
    expect(des.to_s).to eq "API Document 4704"
  end

  it "prints the designation as its docidentifier type" do
    expect(described_class.parse("API SPEC 5L").docid_type).to eq "API"
  end
end
