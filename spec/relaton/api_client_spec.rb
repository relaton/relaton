# frozen_string_literal: true

# The api.relaton.org client (relaton#844): each endpoint, the content
# negotiation (Accept + ?format), the errors, and the cursor pagination.
RSpec.describe Relaton::ApiClient do
  include WebMock::API

  let(:client) { described_class.new }
  let(:base) { "https://api.relaton.org" }

  after { WebMock.reset! }

  def answer(**body)
    { status: 200, body: JSON.generate(body),
      headers: { "Content-Type" => "application/json" } }
  end

  def raw_answer(body, content_type: "application/json")
    { status: 200, body: body,
      headers: { "Content-Type" => content_type } }
  end

  describe "#document" do
    let(:url) { "#{base}/v3/documents/ISO%2FIEC%2015444-2%3A2004" }

    it "asks for JSON by default" do
      stub = stub_request(:get, url)
        .with(query: { "format" => "json" },
              headers: { "Accept" => "application/json" })
        .to_return(answer(key: "ISO/IEC 15444-2:2004"))
      expect(client.document("ISO/IEC 15444-2:2004"))
        .to eq '{"key":"ISO/IEC 15444-2:2004"}'
      assert_requested stub
    end

    it "negotiates the YAML representation" do
      stub = stub_request(:get, url)
        .with(query: { "format" => "yaml" },
              headers: { "Accept" => "application/yaml" })
        .to_return(raw_answer("", content_type: "application/yaml"))
      client.document("ISO/IEC 15444-2:2004", format: "yaml")
      assert_requested stub
    end

    it "negotiates the Relaton XML representation" do
      stub = stub_request(:get, url)
        .with(query: { "format" => "xml" },
              headers: { "Accept" => "application/relaton+xml" })
        .to_return(raw_answer("", content_type: "application/relaton+xml"))
      client.document("ISO/IEC 15444-2:2004", format: "xml")
      assert_requested stub
    end

    it "asks for a publisher realization with the flavor parameter" do
      stub = stub_request(:get, url)
        .with(query: { "format" => "json", "flavor" => "iec" })
        .to_return(answer(key: "ISO/IEC 15444-2:2004"))
      client.document("ISO/IEC 15444-2:2004", flavor: "iec")
      assert_requested stub
    end

    it "escapes a key with a space, slash and colon" do
      stub = stub_request(:get, "#{base}/v3/documents/ISO%2019115-1")
        .with(query: { "format" => "json" })
        .to_return(answer(key: "ISO 19115-1"))
      client.document("ISO 19115-1")
      assert_requested stub
    end
  end

  describe "errors" do
    let(:url) { "#{base}/v3/documents/ISO%209001" }
    let(:query) { { "format" => "json" } }

    it "raises NotFound on a 404 with the problem detail" do
      stub_request(:get, url).with(query: query).to_return(
        status: 404,
        body: JSON.generate(title: "Not found", status: 404,
                            detail: "no such document ISO 9001"),
        headers: { "Content-Type" => "application/problem+json" },
      )
      expect { client.document("ISO 9001") }
        .to raise_error(Relaton::ApiClient::NotFound) do |e|
          expect(e.status).to eq 404
          expect(e.message).to include("no such document ISO 9001")
        end
    end

    it "raises Error on another status" do
      allow(client).to receive(:sleep)
      stub_request(:get, url).with(query: query).to_return(
        status: 503,
        body: JSON.generate(title: "Dataset busy", status: 503,
                            detail: "The dataset is briefly over its query budget."),
        headers: { "Content-Type" => "application/problem+json" },
      )
      expect { client.document("ISO 9001") }
        .to raise_error(Relaton::ApiClient::Error) do |e|
          expect(e).not_to be_a Relaton::ApiClient::NotFound
          expect(e.status).to eq 503
          expect(e.message).to include("briefly over its query budget")
        end
    end

    it "raises Error with the body of a non-problem response" do
      stub_request(:get, url).with(query: query)
        .to_return(status: 500, body: "boom")
      expect { client.document("ISO 9001") }
        .to raise_error(Relaton::ApiClient::Error, /500.*boom/)
    end

    it "reads the message of a zod validation answer" do
      stub_request(:get, url).with(query: query).to_return(
        status: 400,
        body: JSON.generate(success: false,
                            error: { name: "ZodError",
                                     message: "Too small: expected number" }),
      )
      expect { client.document("ISO 9001") }
        .to raise_error(Relaton::ApiClient::Error,
                        /400.*Too small: expected number/)
    end

    it "wraps a transport failure in Relaton::RequestError" do
      stub_request(:get, url).with(query: query).to_timeout
      expect { client.document("ISO 9001") }
        .to raise_error(Relaton::RequestError, /Could not access/)
    end
  end

  describe "transient 429/503 retry (relaton#851)" do
    let(:url) { "#{base}/v3/search" }
    let(:query) { { "q" => "jpeg" } }
    let(:busy) do
      { status: 503,
        body: JSON.generate(title: "Dataset busy",
                            detail: "The dataset is briefly over its query budget."),
        headers: { "Content-Type" => "application/problem+json" } }
    end

    before { allow(client).to receive(:sleep) }

    it "retries a busy GET and returns the answer" do
      stub = stub_request(:get, url).with(query: query)
        .to_return(busy, answer(items: []))
      expect(client.search("jpeg")["items"]).to eq []
      assert_requested stub, times: 2
    end

    it "waits for Retry-After when the API names it" do
      stub_request(:get, url).with(query: query)
        .to_return(busy.merge(headers: busy[:headers].merge("Retry-After" => "2")),
                   answer(items: []))
      expect(client).to receive(:sleep).with(2.0)
      client.search("jpeg")
    end

    it "caps the Retry-After wait" do
      stub_request(:get, url).with(query: query)
        .to_return(busy.merge(headers: busy[:headers].merge("Retry-After" => "60")),
                   answer(items: []))
      expect(client).to receive(:sleep).with(5)
      client.search("jpeg")
    end

    it "backs off without Retry-After, then gives up after MAX_RETRIES" do
      stub = stub_request(:get, url).with(query: query).to_return(busy)
      expect(client).to receive(:sleep).with(0.5).ordered
      expect(client).to receive(:sleep).with(1.0).ordered
      expect { client.search("jpeg") }
        .to raise_error(Relaton::ApiClient::Error, /503.*query budget/)
      assert_requested stub, times: 3
    end

    it "does not retry a POST" do
      stub = stub_request(:post, "#{base}/v3/cite").to_return(busy)
      expect { client.cite(key: "ISO 9001:2015") }
        .to raise_error(Relaton::ApiClient::Error)
      assert_requested stub, times: 1
    end
  end

  describe "#documents" do
    it "sends the filters and parses the page" do
      stub = stub_request(:get, "#{base}/v3/documents")
        .with(query: { "flavor" => "iso", "year" => "2015", "limit" => "2" })
        .to_return(answer(items: [{ key: "ISO 9001:2015" }],
                          next_cursor: "YzI"))
      page = client.documents(flavor: "iso", year: 2015, limit: 2)
      expect(page["items"]).to eq [{ "key" => "ISO 9001:2015" }]
      expect(page["next_cursor"]).to eq "YzI"
      assert_requested stub
    end

    it "omits nil and empty parameters" do
      stub = stub_request(:get, "#{base}/v3/documents")
        .with(query: { "q" => "jpeg" })
        .to_return(answer(items: []))
      client.documents(q: "jpeg", flavor: nil, doctype: "", status: nil)
      assert_requested stub
    end
  end

  describe "#search" do
    it "sends the query and filters" do
      stub = stub_request(:get, "#{base}/v3/search")
        .with(query: { "q" => "jpeg 2000", "flavor" => "iso",
                       "semantic" => "true", "cursor" => "YzI" })
        .to_return(answer(items: [{ key: "ISO/IEC 15444-2:2004" }],
                          facets: {}))
      page = client.search("jpeg 2000", flavor: "iso", semantic: true,
                                        cursor: "YzI")
      expect(page["items"].first["key"]).to eq "ISO/IEC 15444-2:2004"
      assert_requested stub
    end
  end

  describe "#resolve" do
    it "sends the identifier and limit" do
      stub = stub_request(:get, "#{base}/v3/resolve")
        .with(query: { "q" => "ISO 9001", "flavor" => "iso", "limit" => "3" })
        .to_return(answer(parse_ok: true, candidates: [{ key: "ISO 9001:2015" }]))
      page = client.resolve("ISO 9001", flavor: "iso", limit: 3)
      expect(page["candidates"].first["key"]).to eq "ISO 9001:2015"
      assert_requested stub
    end

    it "pages the ranked candidates with each_page (relaton-api-js#269)" do
      first = stub_request(:get, "#{base}/v3/resolve")
        .with(query: { "q" => "ISO 9001", "limit" => "1" })
        .to_return(answer(parse_ok: true, candidates: [{ key: "ISO 9001:2015" }],
                          next_cursor: "MQ"))
      second = stub_request(:get, "#{base}/v3/resolve")
        .with(query: { "q" => "ISO 9001", "limit" => "1", "cursor" => "MQ" })
        .to_return(answer(parse_ok: true, candidates: [{ key: "ISO 9001:2008" }],
                          next_cursor: nil))
      keys = client.each_page("v3/resolve", q: "ISO 9001", limit: 1)
        .flat_map { |page| page["candidates"].map { |c| c["key"] } }
      expect(keys).to eq ["ISO 9001:2015", "ISO 9001:2008"]
      assert_requested first
      assert_requested second
    end
  end

  describe "#facets" do
    it "sends the filters" do
      stub = stub_request(:get, "#{base}/v3/documents/facets")
        .with(query: { "flavor" => "iso", "doctype" => "standard" })
        .to_return(answer(facets: {}))
      expect(client.facets(flavor: "iso", doctype: "standard"))
        .to eq("facets" => {})
      assert_requested stub
    end
  end

  describe "#keys" do
    it "lists a flavor's keys" do
      stub = stub_request(:get, "#{base}/v3/documents/keys")
        .with(query: { "flavor" => "iso", "limit" => "2" })
        .to_return(answer(keys: %w[a b], total: 2))
      expect(client.keys(flavor: "iso", limit: 2)["keys"]).to eq %w[a b]
      assert_requested stub
    end
  end

  describe "document relations" do
    it "gets the realizations" do
      stub = stub_request(:get, "#{base}/v3/documents/ISO%209001/realizations")
        .to_return(answer(realizations: []))
      expect(client.realizations("ISO 9001")).to eq("realizations" => [])
      assert_requested stub
    end

    it "gets the timeline" do
      stub = stub_request(:get, "#{base}/v3/documents/ISO%209001/timeline")
        .to_return(answer(events: []))
      expect(client.timeline("ISO 9001")).to eq("events" => [])
      assert_requested stub
    end

    it "gets the graph with the depth and joined types" do
      stub = stub_request(:get, "#{base}/v3/documents/ISO%209001/graph")
        .with(query: { "depth" => "2", "types" => "cites,obsoletes" })
        .to_return(answer(nodes: []))
      client.graph("ISO 9001", depth: 2, types: %w[cites obsoletes])
      assert_requested stub
    end

    it "gets the citation chain" do
      stub = stub_request(:get, "#{base}/v3/citations/ISO%209001/chain")
        .to_return(answer(chain: []))
      expect(client.chain("ISO 9001")).to eq("chain" => [])
      assert_requested stub
    end
  end

  describe "#cite" do
    it "posts the record and options" do
      stub = stub_request(:post, "#{base}/v3/cite")
        .with(headers: { "Content-Type" => "application/json" }) do |req|
          JSON.parse(req.body) == { "key" => "ISO 9001:2015",
                                    "style" => "iso690" }
        end
        .to_return(answer(citation: "ISO. ISO 9001:2015."))
      expect(client.cite(key: "ISO 9001:2015", style: "iso690")["citation"])
        .to eq "ISO. ISO 9001:2015."
      assert_requested stub
    end
  end

  describe "#validate" do
    it "posts the references and reads the JSON report" do
      stub = stub_request(:post, "#{base}/v3/validate")
        .with(headers: { "Accept" => "application/json" }) do |req|
          JSON.parse(req.body) == { "references" => ["ISO 9001:2015"] }
        end
        .to_return(answer(summary: { total: 1 }))
      expect(JSON.parse(client.validate(references: ["ISO 9001:2015"])))
        .to eq("summary" => { "total" => 1 })
      assert_requested stub
    end

    it "negotiates the markdown report" do
      stub = stub_request(:post, "#{base}/v3/validate")
        .with(query: { "format" => "markdown" },
              headers: { "Accept" => "text/markdown" })
        .to_return(raw_answer("# Citation validation", content_type: "text/markdown"))
      expect(client.validate(text: "ISO 9001:2015", format: "markdown"))
        .to eq "# Citation validation"
      assert_requested stub
    end
  end

  describe "collections and service" do
    it "lists the collections" do
      stub = stub_request(:get, "#{base}/collections")
        .to_return(answer(collections: [{ name: "iso", count: 1 }]))
      expect(client.collections["collections"].first["name"]).to eq "iso"
      assert_requested stub
    end

    it "gets a collection manifest" do
      stub = stub_request(:get, "#{base}/collections/iso/manifest")
        .to_return(answer(version: 1, entries: []))
      expect(client.collection_manifest("iso")["version"]).to eq 1
      assert_requested stub
    end

    it "gets a collection entry's raw record bytes" do
      stub = stub_request(:get, "#{base}/collections/iso/entries/iso-9001")
        .to_return(raw_answer("<bibdata type=\"standard\"/>",
                              content_type: "application/yaml"))
      expect(client.collection_entry("iso", "iso-9001"))
        .to eq "<bibdata type=\"standard\"/>"
      assert_requested stub
    end

    it "gets the flavors, version and status" do
      stub_request(:get, "#{base}/v3/flavors").to_return(answer(flavors: []))
      stub_request(:get, "#{base}/v3/version").to_return(answer(release: "3.0.0"))
      stub_request(:get, "#{base}/v3/status").to_return(answer(ok: true))
      expect(client.flavors).to eq("flavors" => [])
      expect(client.version).to eq("release" => "3.0.0")
      expect(client.status).to eq("ok" => true)
    end
  end

  describe "#each_page" do
    it "follows next_cursor until the pages are exhausted" do
      first = stub_request(:get, "#{base}/v3/search")
        .with(query: { "q" => "jpeg", "limit" => "2" })
        .to_return(answer(items: [{ key: "a" }], next_cursor: "YzI"))
      second = stub_request(:get, "#{base}/v3/search")
        .with(query: { "q" => "jpeg", "limit" => "2", "cursor" => "YzI" })
        .to_return(answer(items: [{ key: "b" }]))
      pages = client.each_page("v3/search", q: "jpeg", limit: 2).to_a
      expect(pages.map { |p| p["items"] }).to eq [[{ "key" => "a" }],
                                                 [{ "key" => "b" }]]
      assert_requested first
      assert_requested second
    end

    it "starts at a cursor the caller supplies" do
      stub = stub_request(:get, "#{base}/v3/documents/keys")
        .with(query: { "flavor" => "iso", "cursor" => "YzI" })
        .to_return(answer(keys: ["b"]))
      expect(client.each_page("v3/documents/keys", flavor: "iso",
                                                 cursor: "YzI").to_a)
        .to eq ["keys" => ["b"]]
      assert_requested stub
    end

    it "collects every item across the pages with all_items" do
      stub_request(:get, "#{base}/v3/documents")
        .with(query: { "flavor" => "iso" })
        .to_return(answer(items: [{ key: "a" }], next_cursor: "YzI"))
      stub_request(:get, "#{base}/v3/documents")
        .with(query: { "flavor" => "iso", "cursor" => "YzI" })
        .to_return(answer(items: [{ key: "b" }]))
      expect(client.all_items("v3/documents", flavor: "iso"))
        .to eq [{ "key" => "a" }, { "key" => "b" }]
    end
  end

  describe "#documents_batch" do
    let(:url) { "#{base}/v3/documents/batch" }

    def row(query)
      { "query" => query, "status" => "found", "key" => query,
        "record" => { "id" => query } }
    end

    def stub_batch(queries, results, format: "json", select: nil)
      expected = { "queries" => queries, "format" => format }
      expected["select"] = select if select
      stub_request(:post, url)
        .with(headers: { "Content-Type" => "application/json" }) do |req|
          JSON.parse(req.body) == expected
        end
        .to_return(answer(results: results,
                          summary: { total: results.length,
                                     found: results.length,
                                     not_found: 0 }))
    end

    it "posts one request and merges the results and summary" do
      queries = ["ISO 9001:2015", "ISO 14001:2015"]
      stub = stub_batch(queries, queries.map { |q| row(q) })
      out = client.documents_batch queries

      expect(out["results"].map { |r| r["query"] }).to eq queries
      expect(out["summary"])
        .to eq("total" => 2, "found" => 2, "not_found" => 0)
      assert_requested stub, times: 1
    end

    it "passes format and the select projection" do
      stub = stub_batch(["ISO 9001:2015"], [row("ISO 9001:2015")],
                        format: "yaml", select: ["id"])
      out = client.documents_batch ["ISO 9001:2015"], format: "yaml",
                                                       select: ["id"]
      expect(out["results"].first["record"]).to eq("id" => "ISO 9001:2015")
      assert_requested stub, times: 1
    end

    it "splits 250 queries into 3 requests and keeps the input order" do
      queries = Array.new(250) { |i| "ISO #{i + 1}:2015" }
      queries.each_slice(100).to_a.each do |chunk|
        stub_batch(chunk, chunk.map { |q| row(q) })
      end
      out = client.documents_batch queries

      expect(out["results"].map { |r| r["query"] }).to eq queries
      expect(out["summary"]["total"]).to eq 250
      assert_requested :post, url, times: 3
    end

    it "raises when one chunk fails" do
      queries = Array.new(150) { |i| "ISO #{i + 1}:2015" }
      first, second = queries.each_slice(100).to_a
      stub_batch(first, first.map { |q| row(q) })
      stub_request(:post, url)
        .with { |req| JSON.parse(req.body)["queries"] == second }
        .to_return(status: 500, body: JSON.generate(detail: "boom"),
                   headers: { "Content-Type" => "application/problem+json" })

      expect { client.documents_batch queries }
        .to raise_error(Relaton::ApiClient::Error, /500.*boom/)
    end
  end

  describe "#validate chunking" do
    let(:url) { "#{base}/v3/validate" }

    def report(results)
      count = ->(verdict) { results.count { |r| r["verdict"] == verdict } }
      { "summary" => { "total" => results.length, "ok" => count.call("ok"),
                       "warning" => count.call("warning"),
                       "error" => count.call("error") },
        "results" => results }
    end

    def stub_validate(chunk)
      results = chunk.map { |ref| { "reference" => ref, "verdict" => "ok" } }
      stub_request(:post, url)
        .with { |req| JSON.parse(req.body) == { "references" => chunk } }
        .to_return(answer(**report(results)))
    end

    it "makes one request for 50 references" do
      refs = Array.new(50) { |i| "ISO #{i + 1}:2015" }
      stub = stub_validate(refs)
      out = JSON.parse(client.validate(references: refs))

      expect(out["summary"]["total"]).to eq 50
      assert_requested stub, times: 1
    end

    it "chunks 120 references into 3 requests and merges the reports" do
      refs = Array.new(120) { |i| "ISO #{i + 1}:2015" }
      refs.each_slice(50).to_a.each { |chunk| stub_validate(chunk) }
      out = JSON.parse(client.validate(references: refs))

      expect(out["results"].map { |r| r["reference"] }).to eq refs
      expect(out["summary"]).to eq("total" => 120, "ok" => 120,
                                   "warning" => 0, "error" => 0)
      assert_requested :post, url, times: 3
    end

    it "chunks a text block over 50 lines" do
      lines = Array.new(60) { |i| "ISO #{i + 1}:2015" }
      lines.each_slice(50).to_a.each { |chunk| stub_validate(chunk) }
      out = JSON.parse(client.validate(text: lines.join("\n")))

      expect(out["summary"]["total"]).to eq 60
      assert_requested :post, url, times: 2
    end

    it "merges markdown reports, sums the summary and renumbers the rows" do
      refs = Array.new(60) { |i| "ISO #{i + 1}:2015" }
      refs.each_slice(50).to_a.each do |chunk|
        rows = chunk.each_with_index.map do |ref, i|
          "| #{i + 1} | #{ref} | ok | #{ref} | |"
        end
        body = (["# Citation validation", "",
                 "#{chunk.length} references: #{chunk.length} ok, 0 warning, 0 error.",
                 "", "| # | Reference | Verdict | Record | Notes |",
                 "|---|---|---|---|---|"] + rows).join("\n") + "\n"
        stub_request(:post, url)
          .with(query: { "format" => "markdown" },
                headers: { "Accept" => "text/markdown" }) do |req|
            JSON.parse(req.body) == { "references" => chunk }
          end
          .to_return(raw_answer(body, content_type: "text/markdown"))
      end

      body = client.validate(references: refs, format: "markdown")
      lines = body.lines.map(&:chomp)

      expect(lines[0]).to eq "# Citation validation"
      expect(lines[2]).to eq "60 references: 60 ok, 0 warning, 0 error."
      expect(lines[6]).to eq "| 1 | ISO 1:2015 | ok | ISO 1:2015 | |"
      expect(lines[55]).to eq "| 50 | ISO 50:2015 | ok | ISO 50:2015 | |"
      expect(lines[56]).to eq "| 51 | ISO 51:2015 | ok | ISO 51:2015 | |"
      expect(lines[65]).to eq "| 60 | ISO 60:2015 | ok | ISO 60:2015 | |"
      expect(lines.length).to eq 66
      assert_requested :post, url, query: { "format" => "markdown" }, times: 2
    end
  end

  describe "configuration" do
    it "uses the configured api_host" do
      Relaton::Db.configuration.api_host = "https://api.example.org/"
      stub = stub_request(:get, "https://api.example.org/v3/version")
        .to_return(answer(release: "3.0.0"))
      expect(described_class.new.host).to eq "https://api.example.org"
      expect(described_class.new.version).to eq("release" => "3.0.0")
      assert_requested stub
    ensure
      Relaton::Db.configuration.api_host = "https://api.relaton.org"
    end

    it "accepts an explicit host" do
      stub = stub_request(:get, "https://other.example.org/v3/status")
        .to_return(answer(ok: true))
      expect(described_class.new(host: "https://other.example.org").status)
        .to eq("ok" => true)
      assert_requested stub
    end
  end
end
