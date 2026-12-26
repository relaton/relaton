# frozen_string_literal: true

describe Relaton::Bsi::HitCollection do
  # One Algolia row, shaped as the shopify_products index returns it.
  def catalogue_hit(designator)
    {
      "objectID" => "1",
      "handle" => "expert-commentary-for-bs-en-iso-13485-2016",
      "title" => "Expert Commentary for BS EN ISO 13485:2016",
      "product_type" => "standard",
      "meta" => {
        "global" => {
          "primaryDesignator" => [designator],
          "publishedDate" => "2022-02-03",
          "publisher" => "BSI",
          "status" => "Current",
          "icsCodesAlgoliaStringArray" => [],
        },
      },
    }
  end

  def stub_catalogue(hits)
    stub_request(:post,
                 "https://575ye157g9-dsn.algolia.net/1/indexes/shopify_products/query")
      .to_return(
        status: 200,
        body: { hits: hits, nbHits: hits.size }.to_json,
        headers: { "Content-Type" => "application/json" },
      )
  end

  # relaton-bsi#22: the storefront added an `SPC-` prefix to the Expert
  # Commentary's product code. pubid cannot read the prefix, so the hit's
  # pubid was nil, the filter dropped it and `Bibliography.get
  # "BS EN ISO 13485:2016 ExComm"` answered nil.
  it "strips the storefront's SPC- product code prefix" do
    stub_catalogue [catalogue_hit("SPC-BS EN ISO 13485 Expert Commentary")]
    hits = described_class.search("BS EN ISO 13485 Ex")
    expect(hits.first.hit[:code]).to eq "BS EN ISO 13485 Expert Commentary"
    expect(hits.first.pubid).to be_a Pubid::Bsi::Identifier
  end

  it "keeps the designator suffix cleanup" do
    stub_catalogue [catalogue_hit("BS 5839-6:2019 LOOSELEAF")]
    expect(described_class.search("BS 5839-6").first.hit[:code])
      .to eq "BS 5839-6:2019"
  end

  it "keeps a code that has no decoration" do
    stub_catalogue [catalogue_hit("BS EN ISO 8848:2022")]
    expect(described_class.search("BS EN ISO 8848").first.hit[:code])
      .to eq "BS EN ISO 8848:2022"
  end
end
