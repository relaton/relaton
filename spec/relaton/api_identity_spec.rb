# frozen_string_literal: true

# API identity audit (relaton#1011): queries whose answer the identity check
# cannot keep are declined before any request (edition-less IHO/ECMA), while
# an undated ISO/IEC query is served by the API in the most-recent-reference
# form. Real models + WebMock.
RSpec.describe "API identity audit" do
  include WebMock::API

  let(:db) { Relaton::Db.new "testcache", nil }
  let(:api) { "https://api.relaton.org/v3/documents" }

  def item(klass, id, type, edition: nil)
    docid = Relaton::Bib::Docidentifier.new(content: id, type: type,
                                            primary: true)
    attrs = { docidentifier: [docid], fetched: Date.today.to_s }
    if edition
      attrs[:edition] = Relaton::Bib::Edition.new(content: edition)
    end
    klass.new(**attrs)
  end

  def iho_item(id, edition:)
    item(Relaton::Iho::ItemData, id, "IHO", edition: edition)
  end

  def ecma_item(id, edition:)
    item(Relaton::Ecma::ItemData, id, "ECMA", edition: edition)
  end

  def stub_doc(path, body)
    stub_request(:get, "#{api}/#{path}")
      .with(headers: { "Accept" => "application/yaml" })
      .to_return(status: 200, body: body,
                 headers: { "Content-Type" => "application/yaml" })
  end

  before do
    FileUtils.rm_rf "testcache"
    Relaton::Db.configure { |config| config.use_api = true }
    Relaton::Db.reset_fallback_counts!
  end

  after do
    WebMock.reset!
    FileUtils.rm_rf "testcache"
    Relaton::Db.reset_configuration!
    Relaton::Db.configure { |config| config.use_api = false }
    Relaton::Db.reset_fallback_counts!
  end

  it "declines an edition-less IHO query without an API request" do
    allow(Relaton::Iho::Bibliography).to receive(:get)
      .and_return iho_item("B-12", edition: "3.0.0")

    doc = db.fetch "IHO B-12"

    expect(doc).to be_instance_of Relaton::Iho::ItemData
    assert_not_requested :any, %r{api\.relaton\.org}
    expect(Relaton::Db.fallback_counts)
      .to eq(relaton_iho: { misses: 0, declines: 1 })
  end

  it "declines an edition-less ECMA query without an API request" do
    allow(Relaton::Ecma::Bibliography).to receive(:get)
      .and_return ecma_item("ECMA-262", edition: "17")

    doc = db.fetch "ECMA-262"

    expect(doc).to be_instance_of Relaton::Ecma::ItemData
    assert_not_requested :any, %r{api\.relaton\.org}
    expect(Relaton::Db.fallback_counts)
      .to eq(relaton_ecma: { misses: 0, declines: 1 })
  end

  it "asks the API for an edition-qualified IHO query and keeps the answer" do
    stub = stub_doc "IHO%20B-12%203.0.0",
                    iho_item("B-12", edition: "3.0.0").to_yaml
    expect(Relaton::Iho::Bibliography).not_to receive(:get)

    doc = db.fetch "IHO B-12 3.0.0"

    expect(doc.docidentifier.first.content).to eq "B-12"
    expect(doc.edition.content).to eq "3.0.0"
    assert_requested stub, times: 1
    expect(Relaton::Db.fallback_counts).to be_empty
  end

  it "asks the API for an edition-qualified ECMA query and keeps the answer" do
    stub = stub_doc "ECMA-262%20ed17",
                    ecma_item("ECMA-262", edition: "17").to_yaml
    expect(Relaton::Ecma::Bibliography).not_to receive(:get)

    doc = db.fetch "ECMA-262 ed17"

    expect(doc.docidentifier.first.content).to eq "ECMA-262"
    expect(doc.edition.content).to eq "17"
    assert_requested stub, times: 1
    expect(Relaton::Db.fallback_counts).to be_empty
  end

  it "is served the undated answer for an undated ISO query" do
    stub = stub_doc "ISO%209001",
                    item(Relaton::Iso::ItemData, "ISO 9001", "ISO").to_yaml
    expect(Relaton::Iso::Bibliography).not_to receive(:get)

    doc = db.fetch "ISO 9001"

    expect(doc.docidentifier.first.content).to eq "ISO 9001"
    assert_requested stub, times: 1
    expect(Relaton::Db.fallback_counts).to be_empty
  end

  it "is served the undated answer for an undated IEC query" do
    stub = stub_doc "IEC%2060068-1",
                    item(Relaton::Iec::ItemData, "IEC 60068-1", "IEC").to_yaml
    expect(Relaton::Iec::Bibliography).not_to receive(:get)

    doc = db.fetch "IEC 60068-1"

    expect(doc.docidentifier.first.content).to eq "IEC 60068-1"
    assert_requested stub, times: 1
    expect(Relaton::Db.fallback_counts).to be_empty
  end

  it "keeps an edition-less IHO query out of a batch request" do
    allow(Relaton::Iho::Bibliography).to receive(:get)
      .and_return iho_item("B-12", edition: "3.0.0")

    docs = db.fetch_many ["IHO B-12"]

    expect(docs.first).to be_instance_of Relaton::Iho::ItemData
    assert_not_requested :any, %r{api\.relaton\.org}
    expect(Relaton::Db.fallback_counts)
      .to eq(relaton_iho: { misses: 0, declines: 1 })
  end
end
