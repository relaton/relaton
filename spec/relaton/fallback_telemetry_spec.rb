# frozen_string_literal: true

# Fallback telemetry (relaton#873): a fetch the API tier does not answer is
# counted by flavor, as a miss (the API was asked and gave no usable answer)
# or a decline (the API was not asked).
RSpec.describe "Relaton::Db fallback counts" do
  include WebMock::API

  let(:db) { Relaton::Db.new "testcache", nil }
  let(:api) { "https://api.relaton.org/v3/documents" }

  def item(klass, id, type, fetched: Date.today)
    docid = Relaton::Bib::Docidentifier.new(content: id, type: type,
                                            primary: true)
    klass.new(docidentifier: [docid], fetched: fetched.to_s)
  end

  def iso_item(id, **) = item(Relaton::Iso::ItemData, id, "ISO", **)

  def gb_item(id) = item(Relaton::Gb::ItemData, id, "Chinese Standard")

  def stub_api(path, status: 200, body: "", headers: {})
    stub_request(:get, "#{api}/#{path}")
      .with(headers: { "Accept" => "application/yaml" })
      .to_return(status: status, body: body,
                 headers: { "Content-Type" => "application/yaml" }.merge(headers))
  end

  def horizon(negative)
    stub_api "GB%2050016-2014", status: 404, body: '{"status":404}',
             headers: {
               "X-Relaton-Negative" => negative,
               "X-Relaton-Flavor" => "gb",
               "X-Relaton-Dataset-Last-Modified" => "2026-12-24",
               "X-Relaton-Dataset-Indexed-At" => "2026-12-25T03:09:54.902Z",
             }
  end

  before do
    FileUtils.rm_rf "testcache"
    Relaton::Db.configure { |c| c.use_api = true }
    Relaton::Db.reset_fallback_counts!
  end

  after do
    WebMock.reset!
    FileUtils.rm_rf "testcache"
    Relaton::Db.reset_configuration!
    Relaton::Db.configure { |c| c.use_api = false }
    Relaton::Db.reset_fallback_counts!
  end

  it "counts nothing while the API answers" do
    stub_api "ISO%2019115-1%3A2014", body: iso_item("ISO 19115-1:2014").to_yaml
    expect(Relaton::Iso::Bibliography).not_to receive(:get)
    db.fetch "ISO 19115-1:2014"
    expect(Relaton::Db.fallback_counts).to be_empty
  end

  it "counts a miss when the API does not hold the reference" do
    stub_api "ISO%2019115-1%3A2014", status: 404, body: '{"status":404}'
    allow(Relaton::Iso::Bibliography).to receive(:get)
      .and_return iso_item("ISO 19115-1:2014")
    db.fetch "ISO 19115-1:2014"
    expect(Relaton::Db.fallback_counts)
      .to eq(relaton_iso: { misses: 1, declines: 0 })
  end

  it "counts a miss when the API answers another document" do
    stub_api "ISO%2019115-1", body: iso_item("ISO 19115-1:2014").to_yaml
    allow(Relaton::Iso::Bibliography).to receive(:get)
      .and_return iso_item("ISO 19115-1:2014")
    db.fetch "ISO 19115-1"
    expect(Relaton::Db.fallback_counts)
      .to eq(relaton_iso: { misses: 1, declines: 0 })
  end

  it "counts a decline when use_api is off" do
    Relaton::Db.configure { |c| c.use_api = false }
    allow(Relaton::Iso::Bibliography).to receive(:get)
      .and_return iso_item("ISO 19115-1:2014")
    db.fetch "ISO 19115-1:2014"
    expect(Relaton::Db.fallback_counts)
      .to eq(relaton_iso: { misses: 0, declines: 1 })
  end

  it "counts a decline for an all-parts reference without asking the API" do
    allow(Relaton::Iso::Bibliography).to receive(:get)
      .and_return iso_item("ISO 19115")
    db.fetch "ISO 19115", nil, all_parts: true
    assert_not_requested :get, /api\.relaton\.org/
    expect(Relaton::Db.fallback_counts)
      .to eq(relaton_iso: { misses: 0, declines: 1 })
  end

  it "counts a decline for a publication date range the flavor filters by" do
    allow(Relaton::Iso::Bibliography).to receive(:get).and_return nil
    db.fetch "ISO 19115-1:2014", nil, publication_date_before: "2015"
    assert_not_requested :get, /api\.relaton\.org/
    expect(Relaton::Db.fallback_counts)
      .to eq(relaton_iso: { misses: 0, declines: 1 })
  end

  it "counts a provisional negative as a miss" do
    horizon "provisional"
    allow(Relaton::Gb::Bibliography).to receive(:get)
      .and_return gb_item("GB 50016-2014")
    db.fetch "GB 50016-2014"
    expect(Relaton::Db.fallback_counts)
      .to eq(relaton_gb: { misses: 1, declines: 0 })
  end

  it "counts no fallback for an authoritative negative that answers " \
     "not-found" do
    horizon "authoritative"
    expect(Relaton::Gb::Bibliography).not_to receive(:get)
    expect(db.fetch("GB 50016-2014")).to be_nil
    expect(Relaton::Db.fallback_counts).to be_empty
  end

  it "counts per flavor and resets" do
    Relaton::Db.configure { |c| c.use_api = false }
    allow(Relaton::Iso::Bibliography).to receive(:get)
      .and_return iso_item("ISO 19115-1:2014")
    allow(Relaton::Gb::Bibliography).to receive(:get).and_return nil
    db.fetch "ISO 19115-1:2014"
    db.fetch "GB 50016-2014"
    db.fetch "GB 50017-2014"

    expect(Relaton::Db.fallback_counts).to eq(
      relaton_iso: { misses: 0, declines: 1 },
      relaton_gb: { misses: 0, declines: 2 },
    )

    Relaton::Db.reset_fallback_counts!
    expect(Relaton::Db.fallback_counts).to be_empty
  end
end
