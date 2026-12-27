describe Relaton::Aia::Parser do
  def parse(row)
    described_class.parse(row)
  end

  # A real row of the 25-10 mailing: a reaffirmed, stabilized standard.
  let(:row) do
    { "designation" => "NAS1514", "revision" => "3", "status" => "R,S",
      "project" => "P755AIA-22424S", "date" => "October 31, 2025",
      "url" => "https://www.aia-aerospace.org/wp-content/uploads/25-10-NAS-Mailing-31-October-2025.pdf",
      "title" => "RADIOGRAPHIC STANDARD FOR CLASSIFICATION OF FUSION WELD DISCONTINUITIES" }
  end

  it "maps a mailing row: designation, title, date, stage and publisher" do
    item = parse(row)
    expect(item.docidentifier.first.content).to eq "NAS1514 Rev 3"
    expect(item.docidentifier.first.type).to eq "AIA"
    expect(item.docidentifier.first.primary).to be true
    expect(item.docidentifier[1].type).to eq "AIA-PROJECT"
    expect(item.docidentifier[1].content).to eq "P755AIA-22424S"
    expect(item.title.first.content).to eq row["title"]
    expect(item.date.map { |d| [d.type, d.at.to_s] }).to eq [["circulated", "2025-10-31"]]
    expect(item.status.stage.content).to eq "reaffirmed"
    expect(item.ext.doctype.content).to eq "standard"
    expect(item.ext.flavor).to eq "aia"
    expect(item.source.first.content).to eq row["url"]
    expect(item.contributor.first.organization.name.first.content)
      .to eq "Aerospace Industries Association of America, Inc."
  end

  it "stages a cancelled row as cancelled" do
    expect(parse(row.merge("status" => "X")).status.stage.content).to eq "cancelled"
  end

  it "stages a new revision as published" do
    expect(parse(row.merge("status" => "**")).status.stage.content).to eq "published"
  end

  it "types a military standard row by its series" do
    item = parse(row.merge("designation" => "MS24665", "revision" => nil,
                           "status" => "**"))
    expect(item.ext.doctype.content).to eq "military-standard"
    expect(item.docidentifier.first.content).to eq "MS24665"
  end

  it "holds no abstract and stamps no fetch date" do
    item = parse(row)
    expect(item.abstract).to be_empty
    expect(item.fetched).to be_nil
  end
end
