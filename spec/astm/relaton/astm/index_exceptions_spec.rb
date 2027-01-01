describe "Relaton::Astm.index_exceptions" do
  # The ASTM deposit that is not a designation (relaton-data-astm#1): the
  # DS67D handbook's front matter, read by the crawler as `ASTM MNLDS67D2016FM`.
  # The machine index leaves it out silently (Relaton::Bsi::INDEX_EXCEPTIONS
  # contract), and Designation.from_doi skips the deposit on the next crawl.
  it "lists the curated non-designation deposit, frozen" do
    exceptions = Relaton::Astm.index_exceptions

    expect(exceptions).to eq ["ASTM MNLDS67D2016FM"]
    expect(exceptions).to be_frozen
    expect(exceptions).to all(be_frozen)
  end
end
