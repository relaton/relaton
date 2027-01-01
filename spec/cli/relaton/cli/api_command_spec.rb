# frozen_string_literal: true

require "json"
require "stringio"

# `relaton search/resolve/documents/document/...` (relaton#844): the CLI's
# surface over the global Relaton Index API (api.relaton.org). Every example
# stubs the endpoint with WebMock.
RSpec.describe "relaton API commands" do
  let(:base) { "https://api.relaton.org" }

  def answer(**body)
    { status: 200, body: JSON.generate(body),
      headers: { "Content-Type" => "application/json" } }
  end

  it "searches the index and prints the ranked page" do
    stub = stub_request(:get, "#{base}/v3/search")
      .with(query: { "q" => "jpeg 2000", "flavor" => "iso", "limit" => "2" })
      .to_return(answer(items: [{ "key" => "ISO/IEC 15444-2:2004" }]))
    expect do
      Relaton::Cli.start(["search", "jpeg 2000", "--flavor", "iso",
                          "--limit", "2"])
    end.to output(/"key": "ISO\/IEC 15444-2:2004"/).to_stdout
    assert_requested stub
  end

  it "prints YAML with --format yaml" do
    stub_request(:get, "#{base}/v3/search")
      .with(query: { "q" => "jpeg" })
      .to_return(answer(items: [{ "key" => "ISO/IEC 15444-2:2004" }]))
    expect do
      Relaton::Cli.start(["search", "jpeg", "--format", "yaml"])
    end.to output(/key: ISO\/IEC 15444-2:2004/).to_stdout
  end

  it "follows every page with --all and drops the exhausted cursor" do
    stub_request(:get, "#{base}/v3/search")
      .with(query: { "q" => "jpeg", "limit" => "1" })
      .to_return(answer(items: [{ "key" => "a" }], next_cursor: "YzI"))
    stub_request(:get, "#{base}/v3/search")
      .with(query: { "q" => "jpeg", "limit" => "1", "cursor" => "YzI" })
      .to_return(answer(items: [{ "key" => "b" }]))
    out = StringIO.new
    original = $stdout
    begin
      $stdout = out
      Relaton::Cli.start(["search", "jpeg", "--limit", "1", "--all"])
    ensure
      $stdout = original
    end
    data = JSON.parse(out.string)
    expect(data["items"].map { |i| i["key"] }).to eq %w[a b]
    expect(data).not_to have_key("next_cursor")
  end

  it "resolves an identifier and prints a table" do
    stub = stub_request(:get, "#{base}/v3/resolve")
      .with(query: { "q" => "ISO 9001" })
      .to_return(answer(parse_ok: true, candidates: [
        { "key" => "ISO 9001:2015", "flavor" => "iso", "title" => "QMS",
          "year" => 2015, "match" => "exact" },
      ]))
    expect do
      Relaton::Cli.start(["resolve", "ISO 9001", "--format", "table"])
    end.to output(/ISO 9001:2015\s+iso\s+QMS\s+2015\s+exact/).to_stdout
    assert_requested stub
  end

  it "follows every candidate page of resolve with --all" do
    stub_request(:get, "#{base}/v3/resolve")
      .with(query: { "q" => "ISO 9001", "limit" => "1" })
      .to_return(answer(parse_ok: true, candidates: [{ "key" => "ISO 9001:2015" }],
                        next_cursor: "MQ"))
    stub_request(:get, "#{base}/v3/resolve")
      .with(query: { "q" => "ISO 9001", "limit" => "1", "cursor" => "MQ" })
      .to_return(answer(parse_ok: true, candidates: [{ "key" => "ISO 9001:2008" }],
                        next_cursor: nil))
    out = StringIO.new
    original = $stdout
    begin
      $stdout = out
      Relaton::Cli.start(["resolve", "ISO 9001", "--limit", "1", "--all"])
    ensure
      $stdout = original
    end
    data = JSON.parse(out.string)
    expect(data["candidates"].map { |c| c["key"] }).to eq ["ISO 9001:2015", "ISO 9001:2008"]
    expect(data).not_to have_key("next_cursor")
  end

  it "lists the index documents" do
    stub = stub_request(:get, "#{base}/v3/documents")
      .with(query: { "flavor" => "iso", "limit" => "2" })
      .to_return(answer(items: [{ "key" => "ISO 9001:2015" }]))
    expect do
      Relaton::Cli.start(["documents", "--flavor", "iso", "--limit", "2"])
    end.to output(/ISO 9001:2015/).to_stdout
    assert_requested stub
  end

  it "negotiates a document's YAML representation" do
    stub = stub_request(:get, "#{base}/v3/documents/ISO%209001")
      .with(query: { "format" => "yaml" },
            headers: { "Accept" => "application/yaml" })
      .to_return(status: 200, body: "---\nkey: ISO 9001\n",
                 headers: { "Content-Type" => "application/yaml" })
    expect do
      Relaton::Cli.start(["document", "ISO 9001", "--format", "yaml"])
    end.to output(/key: ISO 9001/).to_stdout
    assert_requested stub
  end

  it "lists a flavor's keys" do
    stub = stub_request(:get, "#{base}/v3/documents/keys")
      .with(query: { "flavor" => "iso" })
      .to_return(answer(keys: %w[ISO-1 ISO-2], total: 2))
    expect { Relaton::Cli.start(["keys", "iso"]) }
      .to output(/ISO-1/).to_stdout
    assert_requested stub
  end

  it "shows a document's relation graph with the depth and types" do
    stub = stub_request(:get, "#{base}/v3/documents/ISO%209001/graph")
      .with(query: { "depth" => "2", "types" => "cites" })
      .to_return(answer(nodes: []))
    expect do
      Relaton::Cli.start(["graph", "ISO 9001", "--depth", "2",
                          "--types", "cites"])
    end.to output(/"nodes": \[\]/).to_stdout
    assert_requested stub
  end

  it "lists the collections, a manifest, and one entry" do
    stub_request(:get, "#{base}/collections")
      .to_return(answer(collections: [{ name: "iso", count: 1 }]))
    expect { Relaton::Cli.start(["collections"]) }
      .to output(/"name": "iso"/).to_stdout

    stub_request(:get, "#{base}/collections/iso/manifest")
      .to_return(answer(version: 1))
    expect { Relaton::Cli.start(["collections", "iso"]) }
      .to output(/"version": 1/).to_stdout

    stub = stub_request(:get, "#{base}/collections/iso/entries/iso-9001")
      .to_return(status: 200, body: "<bibdata type=\"standard\"/>",
                 headers: { "Content-Type" => "application/yaml" })
    expect { Relaton::Cli.start(["collections", "iso", "iso-9001"]) }
      .to output("<bibdata type=\"standard\"/>\n").to_stdout
    assert_requested stub
  end

  it "cites a document" do
    stub = stub_request(:post, "#{base}/v3/cite")
      .with(body: JSON.generate("key" => "ISO 9001:2015",
                                "style" => "iso690"))
      .to_return(answer(citation: "ISO. ISO 9001:2015."))
    expect do
      Relaton::Cli.start(["cite", "ISO 9001:2015", "--style", "iso690"])
    end.to output(/ISO 9001:2015/).to_stdout
    assert_requested stub
  end

  it "validates references as JSON by default" do
    stub = stub_request(:post, "#{base}/v3/validate")
      .with { |req| JSON.parse(req.body) == { "references" => ["ISO 9001:2015"] } }
      .to_return(answer(summary: { total: 1 }))
    expect { Relaton::Cli.start(["validate", "ISO 9001:2015"]) }
      .to output(/"total": 1/).to_stdout
    assert_requested stub
  end

  it "prints the markdown validation report" do
    stub = stub_request(:post, "#{base}/v3/validate")
      .with(query: { "format" => "markdown" },
            headers: { "Accept" => "text/markdown" })
      .to_return(status: 200, body: "# Citation validation\n",
                 headers: { "Content-Type" => "text/markdown" })
    expect do
      Relaton::Cli.start(["validate", "ISO 9001:2015", "--format", "markdown"])
    end.to output("# Citation validation\n").to_stdout
    assert_requested stub
  end

  it "calls an arbitrary path, and posts with --method POST --data" do
    stub_request(:get, "#{base}/v3/version")
      .to_return(answer(release: "3.0.0"))
    expect { Relaton::Cli.start(["api", "/v3/version"]) }
      .to output(/"release": "3.0.0"/).to_stdout

    stub = stub_request(:post, "#{base}/v3/cite")
      .with(body: JSON.generate("key" => "ISO 9001:2015"))
      .to_return(answer(citation: "ISO 9001:2015."))
    expect do
      Relaton::Cli.start(["api", "v3/cite", "--method", "POST",
                          "--data", '{"key":"ISO 9001:2015"}'])
    end.to output(/ISO 9001:2015/).to_stdout
    assert_requested stub
  end

  it "reports an API error on stderr and exits non-zero" do
    stub_request(:get, "#{base}/v3/documents/ISO%209001")
      .with(query: { "format" => "json" })
      .to_return(status: 404,
                 body: JSON.generate(title: "Not found",
                                     detail: "no such document"),
                 headers: { "Content-Type" => "application/problem+json" })
    expect { Relaton::Cli.start(["document", "ISO 9001"]) }
      .to raise_error(SystemExit) { |e| expect(e.status).to eq 1 }
      .and output(/no such document/).to_stderr
  end

  it "validates 120 references in 3 requests and prints one merged report" do
    refs = Array.new(120) { |i| "ISO #{i + 1}:2015" }
    refs.each_slice(50).to_a.each do |chunk|
      results = chunk.map { |ref| { "reference" => ref, "verdict" => "ok" } }
      stub_request(:post, "#{base}/v3/validate")
        .with { |req| JSON.parse(req.body) == { "references" => chunk } }
        .to_return(answer(summary: { total: chunk.length, ok: chunk.length,
                                     warning: 0, error: 0 },
                          results: results))
    end
    out = StringIO.new
    original = $stdout
    begin
      $stdout = out
      Relaton::Cli.start(["validate", *refs])
    ensure
      $stdout = original
    end
    report = JSON.parse(out.string)

    expect(report["summary"]["total"]).to eq 120
    expect(report["results"].map { |r| r["reference"] }).to eq refs
    assert_requested :post, "#{base}/v3/validate", times: 3
  end

  it "fetches 20 standards in one process and one batch request" do
    codes = Array.new(20) { |i| "ISO #{i + 1}:2015" }
    results = codes.map do |code|
      docid = Relaton::Bib::Docidentifier.new(content: code, type: "ISO",
                                              primary: true)
      item = Relaton::Iso::ItemData.new(docidentifier: [docid],
                                        fetched: Date.today.to_s)
      { "query" => code, "status" => "found", "key" => code,
        "flavor" => "iso", "content" => item.to_yaml }
    end
    stub = stub_request(:post, "#{base}/v3/documents/batch")
      .with do |req|
        body = JSON.parse(req.body)
        body["queries"] == codes && body["format"] == "yaml"
      end
      .to_return(answer(results: results,
                        summary: { total: 20, found: 20, not_found: 0 }))
    allow(Relaton).to receive(:db).and_return(Relaton::Db.new("testcache", nil))
    out = StringIO.new
    original = $stdout
    begin
      $stdout = out
      Relaton::Cli.start(["fetch", *codes, "--api"])
    ensure
      $stdout = original
    end

    codes.each { |code| expect(out.string).to include(code) }
    assert_requested stub, times: 1
    assert_not_requested :get, %r{api\.relaton\.org/v3/documents/}
  ensure
    Relaton::Db.reset_configuration!
    Relaton::Db.configure { |c| c.use_api = false }
  end
end
