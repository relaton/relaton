describe Relaton::Bsi::Scraper do
  context "#owner_entity" do
    let(:hit) { Relaton::Bsi::Hit.new(publisher: "Org Name") }

    it "returns organization" do
      org = Relaton::Bsi::Scraper.send :owner_entity, hit
      expect(org).to be_instance_of Relaton::Bib::Organization
      expect(org.name[0].content).to eq "Org Name"
    end
  end

  # relaton-bsi#22: graphql-client names a definition after the constant that
  # holds it, and `Client#parse` returns an anonymous module, whose temporary
  # name (`#<Module:0x...>`) is not valid GraphQL. The storefront answered
  # every query with a syntax error, and every document fetch raised on a nil
  # result.
  describe ".surface" do
    graphql_name = /\A[A-Za-z_][A-Za-z0-9_]*\z/

    it "names its definitions so the query it sends is valid GraphQL" do
      document = described_class.surface.document

      expect(document::GetProducts.definition_name).to match(graphql_name)
      expect(document::ProductFragment.definition_name).to match(graphql_name)
      expect(document::GetProducts.document.definitions.map(&:name))
        .to all(match(graphql_name))
    end

    it "names a rebuilt surface's definitions the same way" do
      described_class.reset!
      document = described_class.surface.document

      expect(document::GetProducts.definition_name).to match(graphql_name)
    end
  end
end
