describe "Relaton::Aami.index_exceptions" do
  # The AAMI publication that is not a designation (relaton-data-aami#1): the
  # QMS compendium, a book whose own title's semicolon the adapter read as the
  # designation separator. The machine index leaves it out silently
  # (Relaton::Bsi::INDEX_EXCEPTIONS contract).
  it "lists the curated non-designation publication, frozen" do
    exceptions = Relaton::Aami.index_exceptions

    expect(exceptions).to eq ["The Quality Management System Compendium"]
    expect(exceptions).to be_frozen
    expect(exceptions).to all(be_frozen)
  end
end
