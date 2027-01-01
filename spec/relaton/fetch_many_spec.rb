# frozen_string_literal: true

require "json"

# Bulk fetch (relaton#1008): Db#fetch_many answers valid cache hits first,
# sends the API-eligible misses to POST /v3/documents/batch in chunks of 100,
# and falls back to the flavor for misses, unreadable answers and identity
# mismatches without another API request. Real local cache + WebMock.
RSpec.describe "Relaton::Db#fetch_many" do
  include WebMock::API

  let(:db) { Relaton::Db.new "testcache", nil }
  let(:batch_url) { "https://api.relaton.org/v3/documents/batch" }

  def iso_item(id, fetched: Date.today)
    docid = Relaton::Bib::Docidentifier.new(content: id, type: "ISO",
                                            primary: true)
    Relaton::Iso::ItemData.new(docidentifier: [docid], fetched: fetched.to_s)
  end

  def gb_item(id)
    docid = Relaton::Bib::Docidentifier.new(content: id,
                                            type: "Chinese Standard",
                                            primary: true)
    Relaton::Gb::ItemData.new(docidentifier: [docid], fetched: Date.today.to_s)
  end

  def found(query, content: iso_item(query).to_yaml)
    { "query" => query, "status" => "found", "key" => query,
      "flavor" => "iso", "content" => content }
  end

  def not_found(query)
    { "query" => query, "status" => "not_found" }
  end

  def batch_answer(results)
    found = results.count { |result| result["status"] == "found" }
    { status: 200,
      body: JSON.generate(
        results: results,
        summary: { total: results.length, found: found,
                   not_found: results.length - found },
      ),
      headers: { "Content-Type" => "application/json" } }
  end

  def stub_batch(queries, results)
    stub_request(:post, batch_url)
      .with do |req|
        JSON.parse(req.body) == { "queries" => queries, "format" => "yaml" }
      end
      .to_return(batch_answer(results))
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

  it "answers in request order from one batch request and the cache" do
    queries = ["ISO 19115-1:2014", "ISO 9001:2015", "ISO 27001:2013"]
    stub = stub_batch(queries, queries.map { |q| found(q) })
    expect(Relaton::Iso::Bibliography).not_to receive(:get)

    results = db.fetch_many queries

    expect(results.map { |r| r.docidentifier.first.content }).to eq queries
    assert_requested stub, times: 1
    assert_not_requested :get, %r{\Ahttps://api\.relaton\.org/}

    db.fetch_many queries
    assert_requested stub, times: 1
  end

  it "sends only the misses when a valid cache hit answers" do
    cached, missed = "ISO 19115-1:2014", "ISO 9001:2015"
    stub_batch([cached], [found(cached)])
    db.fetch_many [cached]

    WebMock.reset!
    expect(Relaton::Iso::Bibliography).not_to receive(:get)
    stub = stub_batch([missed], [found(missed)])
    results = db.fetch_many [cached, missed]

    expect(results.map { |r| r.docidentifier.first.content })
      .to eq [cached, missed]
    assert_requested stub, times: 1
  end

  it "returns a cached not-found without a request" do
    key = Pubid::Iso::Identifier.parse "ISO 19115-1:2014"
    Relaton::Db::Cache.new("testcache").store(
      key, Relaton::Db::NotFound.new(fetched: Date.today.to_s),
    )
    expect(Relaton::Iso::Bibliography).not_to receive(:get)

    expect(db.fetch_many(["ISO 19115-1:2014"])).to eq [nil]
    assert_not_requested :any, %r{api\.relaton\.org}
  end

  it "chunks over 100 queries" do
    queries = Array.new(101) { |i| "ISO #{2000 + i}:2014" }
    first = queries[0, 100]
    last = queries[100..]
    stub_a = stub_batch(first, first.map { |q| found(q) })
    stub_b = stub_batch(last, last.map { |q| found(q) })

    results = db.fetch_many queries

    expect(results.map { |r| r.docidentifier.first.content }).to eq queries
    assert_requested stub_a, times: 1
    assert_requested stub_b, times: 1
    assert_not_requested :get, %r{api\.relaton\.org}

    db.fetch_many queries
    assert_requested stub_a, times: 1
    assert_requested stub_b, times: 1
  end

  it "falls back to the flavor for a miss, unreadable answer and identity " \
     "mismatch, without another API request" do
    refs = ["ISO 19115-1:2014", "ISO 9001:2015", "ISO 27001:2013",
            "ISO 14001:2015"]
    results = [
      not_found(refs[0]),
      found(refs[1], content: "- [unclosed"),
      # The answer names another document than the query.
      found(refs[2], content: iso_item("ISO 9999:2013").to_yaml),
      found(refs[3]),
    ]
    stub = stub_batch(refs, results)
    allow(Relaton::Iso::Bibliography).to receive(:get) do |query, _year, _opts|
      iso_item(query.to_s)
    end

    answers = db.fetch_many refs

    expect(answers.map { |r| r.docidentifier.first.content }).to eq refs
    assert_requested stub, times: 1
    assert_not_requested :get, %r{api\.relaton\.org}
    expect(Relaton::Iso::Bibliography).to have_received(:get).exactly(3).times
    expect(Relaton::Db.fallback_counts)
      .to eq(relaton_iso: { misses: 3, declines: 0 })
  end

  it "falls back to the flavor when the batch request fails, without a GET" do
    refs = ["ISO 19115-1:2014", "ISO 9001:2015"]
    stub = stub_request(:post, batch_url).to_return(status: 500, body: "")
    allow(Relaton::Iso::Bibliography).to receive(:get) do |query, _year, _opts|
      iso_item(query.to_s)
    end

    answers = db.fetch_many refs

    expect(answers.map { |r| r.docidentifier.first.content }).to eq refs
    assert_requested stub, times: 1
    assert_not_requested :get, %r{api\.relaton\.org}
  end

  it "keeps a publication date range on the existing per-reference path" do
    request = stub_request(:get,
                           "https://api.relaton.org/v3/documents/GB%2050016-2014")
      .with(headers: { "Accept" => "application/yaml" })
      .to_return(status: 200,
                 body: gb_item("GB 50016-2014").to_yaml,
                 headers: { "Content-Type" => "application/yaml" })

    answers = db.fetch_many ["GB 50016-2014"],
                            opts: { publication_date_before: "2024-01-01" }

    expect(answers.first.docidentifier.first.content).to eq "GB 50016-2014"
    assert_requested request, times: 1
    assert_not_requested :post, batch_url
  end

  it "keeps an all-parts query on the existing per-reference path" do
    allow(Relaton::Iso::Bibliography).to receive(:get) { |q, _, _| iso_item(q.to_s) }

    answers = db.fetch_many ["ISO 19115"], opts: { all_parts: true }

    expect(answers.first).to be_instance_of Relaton::Iso::ItemData
    assert_not_requested :any, %r{api\.relaton\.org}
  end

  it "sends no request when use_api is off" do
    Relaton::Db.configure { |c| c.use_api = false }
    allow(Relaton::Iso::Bibliography).to receive(:get) { |q, _, _| iso_item(q.to_s) }

    answers = db.fetch_many ["ISO 19115-1:2014", "ISO 9001:2015"]

    expect(answers.map { |r| r.docidentifier.first.content })
      .to eq ["ISO 19115-1:2014", "ISO 9001:2015"]
    assert_not_requested :any, %r{api\.relaton\.org}
  end
end
