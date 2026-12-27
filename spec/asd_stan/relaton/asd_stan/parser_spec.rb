describe Relaton::AsdStan::Parser do
  def parse(entry)
    described_class.parse(entry)
  end

  # A real heading of the SMS page: the designation and its issue inside the
  # document's own name, and the date its heading ends with.
  let(:sms) do
    { "designation" => "SM 0001 Issue C", "title" => "SMS Standard SM 0001 Issue C",
      "url" => "https://umbraco.asd-europe.org/media/gx5nrxf5/sms-standard-sm-0001-issue-c_20251118.pdf",
      "page" => "https://www.asd-europe.org/standards-specifications/safety-quality/" \
                "safety-management-system-sms-standard/",
      "date" => "2025-11-18" }
  end

  it "maps an SMS heading: designation, title, date, doctype and publisher" do
    item = parse(sms)
    expect(item.docidentifier.first.content).to eq "SM-0001 Issue C"
    expect(item.docidentifier.first.type).to eq "ASD-STAN"
    expect(item.docidentifier.first.primary).to be true
    expect(item.title.first.content).to eq "SMS Standard SM 0001 Issue C"
    expect(item.date.map { |d| [d.type, d.at.to_s] }).to eq [["published", "2025-11-18"]]
    expect(item.status.stage.content).to eq "published"
    expect(item.ext.doctype.content).to eq "safety-management-standard"
    expect(item.ext.flavor).to eq "asd_stan"
    expect(item.source.first.content).to eq sms["url"]
    expect(item.source.map(&:type)).to eq %w[src citation]
    expect(item.contributor.first.organization.name.first.content).to eq "ASD-STAN"
  end

  # The S-Series site headlines the specification as a sentence about it; its
  # predicate is the title.
  it "reads the title a specification site headlines as a sentence" do
    item = parse("designation" => "S1000D",
                 "title" => "S1000D is an international specification for technical publications development",
                 "url" => "https://www.s-series.org/s1000d/")
    expect(item.docidentifier.first.content).to eq "S1000D"
    expect(item.title.first.content)
      .to eq "An international specification for technical publications development"
    expect(item.date).to be_empty
    expect(item.ext.doctype.content).to eq "ips-specification"
  end

  it "maps a checklist: the printed form is the designation, and nothing is dated" do
    item = parse("designation" => "ASD S Series Checklist S1000D (V.1.0)",
                 "title" => "ASD S Series Checklist S1000D (V.1.0)",
                 "url" => "https://umbraco.asd-europe.org/media/ar3nfbsm/asd-s-series-checklist-s1000d-v10.pdf")
    expect(item.docidentifier.first.content).to eq "ASD S Series Checklist S1000D (V.1.0)"
    expect(item.date).to be_empty
    expect(item.ext.doctype.content).to eq "standard"
  end

  it "holds no abstract and stamps no fetch date" do
    item = parse(sms)
    expect(item.abstract).to be_empty
    expect(item.fetched).to be_nil
  end
end
