# frozen_string_literal: true

# The api.relaton.org resolver tier (relaton#535): with `use_api`, a cache
# miss asks `GET /v3/documents/{key}` first, and the flavor's own `get` is
# the fallback for every answer the API cannot give with certainty.
RSpec.describe Relaton::Db::ApiResolver do
  include WebMock::API

  let(:db) { Relaton::Db.new "testcache", nil }
  let(:api) { "https://api.relaton.org/v3/documents" }

  def item(klass, id, type, fetched: Date.today)
    docid = Relaton::Bib::Docidentifier.new(content: id, type: type,
                                            primary: true)
    klass.new(docidentifier: [docid], fetched: fetched.to_s)
  end

  def iso_item(id, **) = item(Relaton::Iso::ItemData, id, "ISO", **)

  def stub_api(path, status: 200, body: "", headers: {})
    stub_request(:get, "#{api}/#{path}")
      .with(headers: { "Accept" => "application/yaml" })
      .to_return(status: status, body: body,
                 headers: { "Content-Type" => "application/yaml" }.merge(headers))
  end

  # An API row also holds the answer's ETag; the rest is a flavor row.
  def rows(dir)
    Relaton::Db::Cache.new(dir).rows.map do |r|
      r.to_h.except("fetched", "etag")
    end
  end

  before do
    FileUtils.rm_rf %w[testcache testcache2]
    Relaton::Db.configure { |c| c.use_api = true }
  end

  after do
    WebMock.reset!
    FileUtils.rm_rf %w[testcache testcache2]
    Relaton::Db.reset_configuration!
    Relaton::Db.configure { |c| c.use_api = false }
  end

  context "a dated reference the API holds" do
    let!(:request) do
      stub_api "ISO%2019115-1%3A2014",
               body: iso_item("ISO 19115-1:2014").to_yaml
    end

    it "answers from the API, not from the flavor" do
      expect(Relaton::Iso::Bibliography).not_to receive(:get)
      bib = db.fetch "ISO 19115-1:2014"
      expect(bib).to be_instance_of Relaton::Iso::ItemData
      expect(bib.docidentifier.first.content).to eq "ISO 19115-1:2014"
      assert_requested request, times: 1
    end

    it "answers the second fetch from the cache" do
      2.times { db.fetch "ISO 19115-1:2014" }
      assert_requested request, times: 1
    end

    it "writes the rows and the document of a flavor fetch" do
      db.fetch "ISO 19115-1:2014"
      Relaton::Db.configure { |c| c.use_api = false }
      allow(Relaton::Iso::Bibliography).to receive(:get)
        .and_return iso_item("ISO 19115-1:2014")
      Relaton::Db.new("testcache2", nil).fetch "ISO 19115-1:2014"
      expect(rows("testcache")).to eq rows("testcache2")
      expect(Relaton::Db::Cache.new("testcache").all)
        .to eq Relaton::Db::Cache.new("testcache2").all
    end
  end

  it "sends the flavor's canonical form of the reference" do
    request = stub_api(
      "RFC%208341",
      body: item(Relaton::Ietf::ItemData, "RFC 8341", "IETF").to_yaml,
    )
    expect(Relaton::Ietf::Bibliography).not_to receive(:get)
    bib = db.fetch "IETF RFC 8341"
    expect(bib.docidentifier.first.content).to eq "RFC 8341"
    assert_requested request, times: 1
  end

  # relaton#977: GB undated / all-parts lookups. A bare code of a multi-part
  # family is answered by the family's all-parts aggregate (relaton-api-js
  # #349), and the Chinese citation form `（所有部分）` asks the same key as
  # the pubid's "(all parts)".
  context "a GB all-parts reference (relaton#977)" do
    def gb_item(id, **) = item(Relaton::Gb::ItemData, id, "Chinese Standard", **)

    it "accepts the all-parts aggregate answer to a bare family code" do
      request = stub_api "GB%2FT%2015843",
                         body: gb_item("GB/T 15843 (all parts)").to_yaml
      expect(Relaton::Gb::Bibliography).not_to receive(:get)
      bib = db.fetch "GB/T 15843"
      expect(bib).to be_instance_of Relaton::Gb::ItemData
      expect(bib.docidentifier.first.content).to eq "GB/T 15843 (all parts)"
      assert_requested request, times: 1
    end

    it "asks the all-parts key for the Chinese citation form" do
      request = stub_api "GB%2FT%2015843%20(all%20parts)",
                         body: gb_item("GB/T 15843 (all parts)").to_yaml
      expect(Relaton::Gb::Bibliography).not_to receive(:get)
      bib = db.fetch "GB/T 15843（所有部分）"
      expect(bib.docidentifier.first.content).to eq "GB/T 15843 (all parts)"
      assert_requested request, times: 1
    end

    it "still asks the flavor when the API answers another family's aggregate" do
      stub_api "GB%2FT%2015843",
               body: gb_item("GB/T 15844 (all parts)").to_yaml
      expect(Relaton::Gb::Bibliography).to receive(:get)
        .and_return gb_item("GB/T 15843.1-2017")
      bib = db.fetch "GB/T 15843"
      expect(bib.docidentifier.first.content).to eq "GB/T 15843.1-2017"
    end
  end

  # relaton#977: metanorma sets the citing document's cutoff on every
  # reference (`publication_date_before`). The API holds one document per
  # key, so it cannot answer a range for a flavor that selects or filters by
  # it (ISO, IEC). A flavor that ignores the range answers the same document
  # with or without it, so its ranged queries are answered by the API as if
  # the range were absent. Without this no GB reference of a metanorma
  # compile reached the API and every one fell back to the openstd scraper.
  context "a reference under a publication date range (relaton#977)" do
    let(:cutoff) { Date.new(2024, 1, 1) }

    def gb_item(id, **) = item(Relaton::Gb::ItemData, id, "Chinese Standard", **)

    it "answers a dated GB reference from the API, not from the flavor" do
      request = stub_api "GB%2FT%2022239-2019",
                         body: gb_item("GB/T 22239-2019").to_yaml
      expect(Relaton::Gb::Bibliography).not_to receive(:get)
      bib = db.fetch "GB/T 22239—2019", nil, publication_date_before: cutoff
      expect(bib).to be_instance_of Relaton::Gb::ItemData
      expect(bib.docidentifier.first.content).to eq "GB/T 22239-2019"
      assert_requested request, times: 1
    end

    it "answers the second ranged fetch from the qualified cache row" do
      request = stub_api "GB%2FT%2022239-2019",
                         body: gb_item("GB/T 22239-2019").to_yaml
      expect(Relaton::Gb::Bibliography).not_to receive(:get)
      2.times do
        db.fetch "GB/T 22239—2019", nil, publication_date_before: cutoff
      end
      assert_requested request, times: 1
    end

    it "answers an undated GB reference from the API" do
      request = stub_api "GB%2FT%2022239",
                         body: gb_item("GB/T 22239").to_yaml
      expect(Relaton::Gb::Bibliography).not_to receive(:get)
      bib = db.fetch "GB/T 22239", nil, publication_date_before: cutoff
      expect(bib.docidentifier.first.content).to eq "GB/T 22239"
      assert_requested request, times: 1
    end

    it "answers the Chinese all-parts form from the API" do
      request = stub_api "GB%2FT%2018336%20(all%20parts)",
                         body: gb_item("GB/T 18336 (all parts)").to_yaml
      expect(Relaton::Gb::Bibliography).not_to receive(:get)
      bib = db.fetch "GB/T 18336（所有部分）", nil,
                     publication_date_before: cutoff
      expect(bib.docidentifier.first.content).to eq "GB/T 18336 (all parts)"
      assert_requested request, times: 1
    end

    it "marks the ISO-family flavors as filtering by the range" do
      expect(Relaton::Iso::Processor.new.filters_date_range?).to be true
      expect(Relaton::Iec::Processor.new.filters_date_range?).to be true
      expect(Relaton::Gb::Processor.new.filters_date_range?).to be false
    end
  end

  # relaton#990: a 404 carrying the dataset horizon (relaton-api-js#354).
  # An authoritative negative for a flavor whose dataset is the authority
  # (GB) and a dated key answers not-found without asking the flavor
  # scraper, and is cached; provisional negatives, horizon-less 404s and
  # non-opted flavors keep the flavor fallback.
  context "a dataset-horizon negative (relaton#990)" do
    def gb_item(id, **) = item(Relaton::Gb::ItemData, id, "Chinese Standard", **)

    def horizon(negative:)
      stub_api "GB%2050016-2014", status: 404, body: '{"status":404}',
               headers: {
                 "X-Relaton-Negative" => negative,
                 "X-Relaton-Flavor" => "gb",
                 "X-Relaton-Dataset-Last-Modified" => "2026-12-24",
                 "X-Relaton-Dataset-Indexed-At" => "2026-12-25T03:09:54.902Z",
               }
    end

    it "skips the flavor for an authoritative GB negative and caches not-found" do
      request = horizon(negative: "authoritative")
      expect(Relaton::Gb::Bibliography).not_to receive(:get)
      expect(db.fetch("GB 50016-2014")).to be_nil
      expect(rows("testcache").map { _1["status"] }).to eq ["not_found"]
      expect(db.fetch("GB 50016-2014")).to be_nil
      assert_requested request, times: 1
    end

    it "keeps the flavor fallback for a provisional GB negative" do
      request = horizon(negative: "provisional")
      expect(Relaton::Gb::Bibliography).to receive(:get)
        .and_return gb_item("GB 50016-2014")
      bib = db.fetch("GB 50016-2014")
      expect(bib.docidentifier.first.content).to eq "GB 50016-2014"
      assert_requested request, times: 1
    end

    it "keeps the flavor fallback for an authoritative negative of a non-opted flavor" do
      request = stub_api(
        "ISO%2019115-1%3A2014", status: 404, body: '{"status":404}',
        headers: {
          "X-Relaton-Negative" => "authoritative",
          "X-Relaton-Flavor" => "iso",
          "X-Relaton-Dataset-Last-Modified" => "2026-12-27",
          "X-Relaton-Dataset-Indexed-At" => "2026-12-29T01:31:12.872Z",
        },
      )
      expect(Relaton::Iso::Bibliography).to receive(:get)
        .and_return iso_item("ISO 19115-1:2014")
      bib = db.fetch("ISO 19115-1:2014")
      expect(bib.docidentifier.first.content).to eq "ISO 19115-1:2014"
      assert_requested request, times: 1
    end

    it "keeps the flavor fallback for a 404 without the horizon headers" do
      request = stub_api "GB%2050016-2014", status: 404, body: '{"status":404}'
      expect(Relaton::Gb::Bibliography).to receive(:get)
        .and_return gb_item("GB 50016-2014")
      expect(db.fetch("GB 50016-2014")).to be_instance_of Relaton::Gb::ItemData
      assert_requested request, times: 1
    end

    it "answers a ranged GB fetch from an authoritative negative and caches the ranged miss" do
      cutoff = Date.new(2024, 1, 1)
      request = horizon(negative: "authoritative")
      expect(Relaton::Gb::Bibliography).not_to receive(:get)
      expect(db.fetch("GB 50016-2014", nil, publication_date_before: cutoff)).to be_nil
      expect(db.fetch("GB 50016-2014", nil, publication_date_before: cutoff)).to be_nil
      assert_requested request, times: 1
      expect(rows("testcache").map { _1["status"] }).to eq ["not_found"]
    end
  end

  # relaton#990: a ranged lookup that answers nil (no edition in the range,
  # or absent) is cached under the range-qualified key, so a repeated
  # reference with the same cutoff does not refetch; an expired negative is
  # refetched after UNDATED_TTL.
  context "a ranged miss is cached (relaton#990)" do
    let(:cutoff) { "2015-01-01" }

    it "serves a repeated ranged miss from the cache without refetching" do
      allow(Relaton::Iso::Bibliography).to receive(:get).and_return nil
      2.times { expect(db.fetch("ISO 19115-1:2014", nil, publication_date_before: cutoff)).to be_nil }
      expect(Relaton::Iso::Bibliography).to have_received(:get).once
      expect(rows("testcache").map { _1["status"] }).to eq ["not_found"]
    end

    it "refetches a ranged negative that is older than UNDATED_TTL" do
      allow(Relaton::Iso::Bibliography).to receive(:get).and_return nil
      qualified = "ISO 19115-1:2014@range:before=#{cutoff}"
      Relaton::Db::Cache.new("testcache").store(
        qualified, Relaton::Db::NotFound.new(fetched: (Date.today - 61).to_s),
      )
      expect(db.fetch("ISO 19115-1:2014", nil, publication_date_before: cutoff)).to be_nil
      expect(Relaton::Iso::Bibliography).to have_received(:get).once
    end
  end

  context "falls back to the flavor" do
    before do
      allow(Relaton::Iso::Bibliography).to receive(:get)
        .and_return iso_item("ISO 19115-1:2014")
    end

    def expect_flavor_answer(ref = "ISO 19115-1:2014")
      bib = db.fetch ref
      assert_requested :get, /api\.relaton\.org/, times: 1
      expect(Relaton::Iso::Bibliography).to have_received(:get)
      expect(bib.docidentifier.first.content).to eq "ISO 19115-1:2014"
    end

    it "when the API does not hold the reference" do
      stub_api "ISO%2019115-1%3A2014", status: 404,
                                       body: '{"status":404}'
      expect_flavor_answer
    end

    it "when the API fails" do
      stub_api "ISO%2019115-1%3A2014", status: 500
      expect_flavor_answer
    end

    it "when the API times out" do
      stub_request(:get, "#{api}/ISO%2019115-1%3A2014").to_timeout
      expect_flavor_answer
    end

    it "when the API answers a body the flavor cannot read" do
      stub_api "ISO%2019115-1%3A2014", body: "- [unclosed"
      expect_flavor_answer
    end

    it "when the API answers another document than the reference names" do
      # The API has no undated logic: `ISO 19115-1` answers the 2014 record.
      stub_api "ISO%2019115-1", body: iso_item("ISO 19115-1:2014").to_yaml
      expect_flavor_answer "ISO 19115-1"
    end

    it "when the API answers YAML that is not a document" do
      stub_api "ISO%2019115-1%3A2014", body: "--- []\n"
      expect_flavor_answer
    end

    it "without a request for a publication date range" do
      db.fetch "ISO 19115-1:2014", nil, publication_date_before: "2015"
      expect(Relaton::Iso::Bibliography).to have_received(:get)
      assert_not_requested :get, /api\.relaton\.org/
    end

    it "without a request for an all-parts reference" do
      db.fetch "ISO 19115", nil, all_parts: true
      expect(Relaton::Iso::Bibliography).to have_received(:get)
      assert_not_requested :get, /api\.relaton\.org/
    end
  end

  it "escapes a slash in the reference as part of one path segment" do
    request = stub_api(
      "ISO%2FIEC%2027001%3A2022",
      body: iso_item("ISO/IEC 27001:2022").to_yaml,
    )
    db.fetch "ISO/IEC 27001:2022"
    assert_requested request, times: 1
  end

  it "joins an api_host that ends with a slash" do
    Relaton::Db.configure { |c| c.api_host = "https://api.relaton.org/" }
    request = stub_api "ISO%2019115-1%3A2014",
                       body: iso_item("ISO 19115-1:2014").to_yaml
    db.fetch "ISO 19115-1:2014"
    assert_requested request, times: 1
  end

  # The local store is the API tier's cache (relaton#536): what an online
  # fetch through the API writes is what offline resolution reads.
  context "the local store as the API tier's cache" do
    let(:ref) { "ISO 19115-1:2014" }
    let(:path) { "ISO%2019115-1%3A2014" }
    let(:stale) { iso_item(ref, fetched: Date.today - 61) }

    def docid(bib) = bib.docidentifier.first.content

    def fetched_dates
      Relaton::Db::Cache.new("testcache").rows.map { _1["fetched"] }.uniq
    end

    # Seed the cache, with the API off, with a flavor answer whose rows
    # are 61 days old. Each example then stubs `get` again.
    def seed_stale
      Relaton::Db.configuration.use_api = false
      allow(Relaton::Iso::Bibliography).to receive(:get).and_return stale
      db.fetch ref
      Relaton::Db.configuration.use_api = true
    end

    it "populates what offline resolution consumes" do
      request = stub_api path, body: iso_item(ref).to_yaml
      db.fetch ref
      Relaton::Db.configure { |c| c.offline = true }
      expect(Relaton::Iso::Bibliography).not_to receive(:get)
      expect(docid(Relaton::Db.new("testcache", nil).fetch(ref))).to eq ref
      assert_requested request, times: 1
    end

    it "serves a stale row when the API and the flavor both fail" do
      seed_stale
      request = stub_api path, status: 500
      allow(Relaton::Iso::Bibliography).to receive(:get)
        .and_raise Relaton::RequestError, "no network"
      expect { expect(docid(db.fetch(ref))).to eq ref }
        .to output(/WARN.*cached entry fetched #{Date.today - 61}/)
        .to_stderr_from_any_process
      expect(fetched_dates).to eq [(Date.today - 61).to_s]
      assert_requested request, times: 1
    end

    it "replaces a stale row with the API answer" do
      seed_stale
      request = stub_api path, body: iso_item(ref).to_yaml
      expect(Relaton::Iso::Bibliography).not_to receive(:get)
      expect(docid(db.fetch(ref))).to eq ref
      expect(fetched_dates).to eq [Date.today.to_s]
      assert_requested request, times: 1
    end
  end

  # A stale row the API wrote revalidates with its ETag: a 304 keeps the
  # cached document for another TTL, with no body and no flavor call.
  context "ETag revalidation" do
    let(:ref) { "ISO 19115-1:2014" }
    let(:url) { "#{api}/ISO%2019115-1%3A2014" }
    let(:etag) { '"v1"' }

    def docid(bib) = bib.docidentifier.first.content

    def cache = Relaton::Db::Cache.new("testcache")

    def fetched_dates = cache.rows.map { _1["fetched"] }.uniq

    def etags = cache.rows.map { _1["etag"] }.uniq

    def answer(status: 200, body: "", etag: nil)
      headers = { "Content-Type" => "application/yaml" }
      headers["ETag"] = etag if etag
      { status: status, body: body, headers: headers }
    end

    # An API answer 61 days old, with its ETag.
    def seed_api_stale
      stub_request(:get, url).to_return(
        answer(body: iso_item(ref, fetched: Date.today - 61).to_yaml,
               etag: etag),
      )
      db.fetch ref
      WebMock.reset!
    end

    def conditional
      stub_request(:get, url)
        .with(headers: { "Accept" => "application/yaml",
                         "If-None-Match" => etag })
    end

    it "keeps the ETag of an API answer" do
      stub_request(:get, url).to_return(
        answer(body: iso_item(ref).to_yaml, etag: etag),
      )
      db.fetch ref
      expect(etags).to eq [etag]
    end

    it "keeps no ETag for a flavor answer" do
      stub_request(:get, url).to_return(answer(status: 404))
      allow(Relaton::Iso::Bibliography).to receive(:get)
        .and_return iso_item(ref)
      db.fetch ref
      expect(etags).to eq [nil]
    end

    it "keeps the cached document on a 304" do
      seed_api_stale
      request = conditional.to_return(answer(status: 304, etag: etag))
      expect(Relaton::Iso::Bibliography).not_to receive(:get)
      expect(docid(db.fetch(ref))).to eq ref
      expect(fetched_dates).to eq [Date.today.to_s]
      expect(etags).to eq [etag]
      assert_requested request, times: 1
      # valid again: the next fetch makes no request
      db.fetch ref
      assert_requested :get, url, times: 1
    end

    it "replaces the document and the ETag on a 200" do
      seed_api_stale
      request = conditional.to_return(
        answer(body: iso_item(ref).to_yaml, etag: '"v2"'),
      )
      expect(Relaton::Iso::Bibliography).not_to receive(:get)
      db.fetch ref
      expect(fetched_dates).to eq [Date.today.to_s]
      expect(etags).to eq ['"v2"']
      assert_requested request, times: 1
    end

    it "asks the flavor when the revalidation fails" do
      seed_api_stale
      request = conditional.to_return(answer(status: 500))
      allow(Relaton::Iso::Bibliography).to receive(:get)
        .and_return iso_item(ref)
      db.fetch ref
      expect(Relaton::Iso::Bibliography).to have_received(:get)
      expect(fetched_dates).to eq [Date.today.to_s]
      expect(etags).to eq [nil]
      assert_requested request, times: 1
    end

    it "keeps no ETag when the revalidation answers another document" do
      seed_api_stale
      request = conditional.to_return(
        answer(body: iso_item("ISO 19115-1:2003").to_yaml, etag: '"v2"'),
      )
      allow(Relaton::Iso::Bibliography).to receive(:get)
        .and_return iso_item(ref)
      db.fetch ref
      expect(Relaton::Iso::Bibliography).to have_received(:get)
      expect(etags).to eq [nil]
      assert_requested request, times: 1
    end

    it "asks the flavor when the stale document does not read back" do
      seed_api_stale
      conditional.to_return(answer(status: 304, etag: etag))
      # The first read is the stale document's; later reads are the
      # flavor answer's, as Db returns it.
      calls = 0
      processor = Relaton::Db::Registry.instance[:relaton_iso]
      allow(processor).to receive(:from_xml).and_wrap_original do |m, xml|
        calls += 1
        raise ArgumentError, "bad xml" if calls == 1

        m.call(xml)
      end
      allow(Relaton::Iso::Bibliography).to receive(:get)
        .and_return iso_item(ref)
      db.fetch ref
      expect(Relaton::Iso::Bibliography).to have_received(:get)
      expect(etags).to eq [nil]
    end

    it "sends no If-None-Match with no_cache" do
      seed_api_stale
      request = stub_request(:get, url).to_return(
        answer(body: iso_item(ref).to_yaml, etag: '"v2"'),
      )
      db.fetch ref, nil, no_cache: true
      assert_requested(:get, url, times: 1) do |req|
        !req.headers.key?("If-None-Match")
      end
      assert_requested request, times: 1
    end

    it "sends no If-None-Match for a stale row with no ETag" do
      Relaton::Db.configuration.use_api = false
      allow(Relaton::Iso::Bibliography).to receive(:get)
        .and_return iso_item(ref, fetched: Date.today - 61)
      db.fetch ref
      Relaton::Db.configuration.use_api = true
      request = stub_request(:get, url).to_return(
        answer(body: iso_item(ref).to_yaml, etag: etag),
      )
      db.fetch ref
      assert_requested(:get, url, times: 1) do |req|
        !req.headers.key?("If-None-Match")
      end
      assert_requested request, times: 1
      expect(etags).to eq [etag]
    end
  end

  it "makes no request in offline mode" do
    Relaton::Db.configure { |c| c.offline = true }
    expect { db.fetch "ISO 19115-1:2014" }
      .to raise_error Relaton::NotInLocalStoreError
    assert_not_requested :get, /api\.relaton\.org/
  end

  it "makes no request when use_api is off" do
    Relaton::Db.configure { |c| c.use_api = false }
    allow(Relaton::Iso::Bibliography).to receive(:get)
      .and_return iso_item("ISO 19115-1:2014")
    db.fetch "ISO 19115-1:2014"
    assert_not_requested :get, /api\.relaton\.org/
  end

  # A DOI is one remote identity however it is spelled (relaton#910). The API
  # is asked for the canonical remote key the server folds every spelling
  # into (`Relaton::Doi::Key`, mirrored from its `keys.ts`), so one shared
  # entry answers them all, and the flavor's own Crossref/DataCite fetches --
  # and the enrichment lookups of relaton#907, which is what a cold DOI fetch
  # costs -- are made only for an entry the API does not hold.
  #
  # `Db#fetch` routes the `doi:`-prefixed spellings (`DOI`'s default prefix is
  # `^doi:`); the doi.org URL and the bare form are `Relaton::Doi.get`'s own,
  # which folds them with `Doi.doi_of`, and are pinned in `spec/doi`'s
  # `key_spec.rb` as the server pins them.
  context "a DOI reference" do
    let(:doi) { "10.1002/9781118653128" }
    let(:path) { "doi%3A10.1002%2F9781118653128" }
    let(:url) { "#{api}/#{path}" }

    # A DOI the flavor's Crossref path would have enriched: the shared entry
    # carries what a cold fetch would have asked Crossref for.
    def doi_item(id = doi, fetched: Date.today)
      parent = Relaton::Bib::ItemData.new(
        title: [Relaton::Bib::Title.new(content: "The Haiti Reader")],
      )
      relation = [Relaton::Bib::Relation.new(type: "partOf", bibitem: parent)]
      item(Relaton::Bib::ItemData, id, "DOI", fetched: fetched).tap do |bib|
        bib.relation = relation
      end
    end

    def answer(status: 200, body: nil, etag: nil, **headers)
      headers = { "Content-Type" => "application/yaml" }.merge(headers)
      headers["ETag"] = etag if etag
      { status: status, body: body.to_s, headers: headers }
    end

    def docid_of(bib) = bib.docidentifier.first.content

    # A `Retry-After` deadline belongs to the Ractor, not to a `Db`, so a 503
    # in one example would silence the API tier for the rest of the suite.
    after { described_class.reset_backoff! }

    before { allow(Relaton::Doi).to receive(:get).and_return(doi_item) }

    it "answers the shared entry, with its enrichment, and asks no upstream" do
      request = stub_request(:get, url)
        .to_return(answer(body: doi_item.to_yaml))
      bib = db.fetch "doi:#{doi}"
      expect(docid_of(bib)).to eq doi
      expect(bib.relation.first.type).to eq "partOf"
      expect(Relaton::Doi).not_to have_received(:get)
      assert_requested request, times: 1
    end

    it "answers the second fetch from the local cache" do
      request = stub_request(:get, url).to_return(answer(body: doi_item.to_yaml))
      2.times { db.fetch "doi:#{doi}" }
      assert_requested request, times: 1
    end

    # The flavor's cache key keeps the case the reference was printed in and
    # a directory-style trailing slash, and `Pubid::Doi` keys no DOI with a
    # space after its colon; the API is keyed by none of those: one request
    # path answers all four.
    it "asks one path for every spelling of one DOI" do
      stub_request(:get, url).to_return(answer(body: doi_item.to_yaml))
      spellings = ["doi:#{doi}", "DOI:10.1002/9781118653128", "doi:#{doi}/",
                   "doi: 10.1002/9781118653128"]
      spellings.each do |ref|
        dir = Dir.mktmpdir
        begin
          expect(docid_of(Relaton::Db.new(dir, nil).fetch(ref))).to eq doi
        ensure
          FileUtils.rm_rf dir
        end
      end
      assert_requested :get, url, times: spellings.size
    end

    # None of these has a pubid cache key, so before the remote key the API
    # tier was skipped for them and they went straight to Crossref. The API
    # keys each of them as it is written (the server folds a query into the
    # key of a `doi:` form, and cuts it only from a doi.org URL), so this is
    # a request the shared cache answers with its own negative.
    it "asks for a spelling the flavor's pubid cannot key" do
      %w[doi:10.1002/abc?utm_source=ref doi:10.1002/abc#page-1].each do |ref|
        stub_request(:get, "#{api}/#{Relaton::Db::ApiResolver.escape(ref)}")
          .to_return(answer(status: 404, body: '{"status":404}'))
        dir = Dir.mktmpdir
        begin
          Relaton::Db.new(dir, nil).fetch ref
        ensure
          FileUtils.rm_rf dir
        end
      end
      assert_requested :get, "#{api}/doi%3A10.1002%2Fabc%3Futm_source%3Dref",
                        times: 1
      assert_requested :get, "#{api}/doi%3A10.1002%2Fabc%23page-1", times: 1
      expect(Relaton::Doi).to have_received(:get).twice
    end

    it "falls back to the flavor when the API holds no entry" do
      stub_request(:get, url).to_return(answer(status: 404, body: '{"status":404}'))
      expect(docid_of(db.fetch("doi:#{doi}"))).to eq doi
      expect(Relaton::Doi).to have_received(:get).with(be_a(Pubid::Identifier))
    end

    it "answers another document's entry to the flavor, not to the caller" do
      stub_request(:get, url).to_return(answer(body: doi_item("10.1002/9781119967033").to_yaml))
      expect(docid_of(db.fetch("doi:#{doi}"))).to eq doi
      expect(Relaton::Doi).to have_received(:get)
    end

    # A negative is the upstream's own miss, cached for seconds by the API.
    # It is never cached here: a local not_found row is the flavor's answer.
    it "caches no not_found row for the API's negative answer" do
      stub_request(:get, url).to_return(
        answer(status: 404, body: '{"status":404}',
               "X-Relaton-Cache" => "negative",
               "Cache-Control" => "public, max-age=60, stale-while-revalidate=300"),
      )
      expect(docid_of(db.fetch("doi:#{doi}"))).to eq doi
      expect(rows("testcache").map { _1["status"] }).to eq ["doc"]
      expect(Relaton::Doi).to have_received(:get)
    end

    # `X-Relaton-Cache: stale`: the API's upstream could not confirm the entry
    # just now, so the entry is answered with a warning, and the flavor is not
    # asked -- a stale shared answer beats a cold DOI fetch that may not
    # answer at all (relaton#907).
    it "answers a stale entry, with a warning, and keeps its ETag" do
      request = stub_request(:get, url).to_return(
        answer(body: doi_item.to_yaml, etag: '"v1"', "X-Relaton-Cache" => "stale"),
      )
      expect do
        expect(docid_of(db.fetch("doi:#{doi}"))).to eq doi
      end.to output(/WARN.*api\.relaton\.org: answered a stale entry/)
        .to_stderr_from_any_process
      expect(Relaton::Doi).not_to have_received(:get)
      expect(Relaton::Db::Cache.new("testcache").rows.map { _1["etag"] }.uniq)
        .to eq ['"v1"']
      assert_requested request, times: 1
    end

    # A 503 means the API's upstream is down, which is not a miss: the flavor
    # answers, and the API tier is not asked again until the seconds of its
    # `Retry-After` have passed.
    it "falls back on a 503 and honours its Retry-After" do
      stub_request(:get, /api\.relaton\.org/).to_return(
        answer(status: 503, body: '{"type":"about:blank","status":503}',
               "Retry-After" => "60"),
      )
      expect(docid_of(db.fetch("doi:#{doi}"))).to eq doi
      assert_requested :get, /api\.relaton\.org/, times: 1

      allow(Relaton::Doi).to receive(:get).and_return(doi_item("10.1002/9781119967033"))
      expect do
        expect(docid_of(db.fetch("doi:10.1002/9781119967033"))).to eq "10.1002/9781119967033"
      end.to output(/api\.relaton\.org: backing off after HTTP 503/)
        .to_stderr_from_any_process
      expect(Relaton::Doi).to have_received(:get).twice
      assert_requested :get, /api\.relaton\.org/, times: 1
    end

    it "asks the API again once the Retry-After has passed" do
      stub_request(:get, /api\.relaton\.org/).to_return(
        answer(status: 503, body: '{"status":503}', "Retry-After" => "1"),
      )
      allow(Relaton::Doi).to receive(:get).and_return(doi_item("10.1002/abc"))
      fetch_fresh = lambda do |ref|
        dir = Dir.mktmpdir
        begin
          Relaton::Db.new(dir, nil).fetch ref
        ensure
          FileUtils.rm_rf dir
        end
      end
      fetch_fresh.call "doi:10.1002/abc"   # 503: the flavor answers, and the
      fetch_fresh.call "doi:10.1002/abc-2"  # API tier is skipped for 1 s
      assert_requested :get, /api\.relaton\.org/, times: 1

      sleep 1.01
      fetch_fresh.call "doi:10.1002/abc-3"
      assert_requested :get, /api\.relaton\.org/, times: 2
    end

    # RFC 9110 allows a date here. Scanning digits out of it would yield the
    # day-of-month, so an unparseable hint backs off nothing.
    it "backs off for no time when the Retry-After is an HTTP-date" do
      stub_request(:get, /api\.relaton\.org/).to_return(
        answer(status: 503, body: '{"status":503}',
               "Retry-After" => "Fri, 25 Dec 2026 04:00:00 GMT"),
      )
      db.fetch "doi:#{doi}"
      db.fetch "doi:10.1002/9781119967033"
      assert_requested :get, /api\.relaton\.org/, times: 2
    end

    it "makes no request in offline mode" do
      Relaton::Db.configure { |c| c.offline = true }
      expect { db.fetch "doi:#{doi}" }.to raise_error Relaton::NotInLocalStoreError
      assert_not_requested :get, /api\.relaton\.org/
    end

    it "makes no request when use_api is off" do
      Relaton::Db.configure { |c| c.use_api = false }
      expect(docid_of(db.fetch("doi:#{doi}"))).to eq doi
      expect(Relaton::Doi).to have_received(:get)
      assert_not_requested :get, /api\.relaton\.org/
    end

    # The ETag of a shared entry revalidates the stale row it wrote: a 304
    # keeps the cached document, fetched today, with no body and no flavor call.
    context "the ETag of a stale shared entry" do
      let(:etag) { '"v1"' }

      def cache = Relaton::Db::Cache.new("testcache")

      def seed_api_stale
        stub_request(:get, url).to_return(
          answer(body: doi_item(fetched: Date.today - 61).to_yaml, etag: etag),
        )
        db.fetch "doi:#{doi}"
        WebMock.reset!
      end

      def conditional
        stub_request(:get, url)
          .with(headers: { "Accept" => "application/yaml",
                           "If-None-Match" => etag })
      end

      it "sends If-None-Match for the stale row and keeps it on a 304" do
        seed_api_stale
        request = conditional.to_return(answer(status: 304, etag: etag))
        expect(Relaton::Doi).not_to receive(:get)
        expect(docid_of(db.fetch("doi:#{doi}"))).to eq doi
        expect(cache.rows.map { _1["fetched"] }.uniq).to eq [Date.today.to_s]
        assert_requested request, times: 1
      end

      it "replaces the document and the ETag on a 200" do
        seed_api_stale
        request = conditional.to_return(
          answer(body: doi_item.to_yaml, etag: '"v2"'),
        )
        expect(Relaton::Doi).not_to receive(:get)
        db.fetch "doi:#{doi}"
        expect(cache.rows.map { _1["etag"] }.uniq).to eq ['"v2"']
        assert_requested request, times: 1
      end
    end
  end
end
