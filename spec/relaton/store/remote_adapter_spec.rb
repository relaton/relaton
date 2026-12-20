# frozen_string_literal: true

# The store-protocol remote adapter over api.relaton.org (relaton#555):
# the HTTP mapping of Lutaml::Store::Protocol::RemoteAdapter against the
# API's /v3/store endpoints (relaton-api-js#160).
RSpec.describe Relaton::Store::RemoteAdapter do
  include WebMock::API

  let(:base) { "https://api.relaton.org" }
  let(:adapter) { described_class.new(base: base, token: "secret") }
  let(:object_url) { "#{base}/v3/store/objects/ISO%2019115-1%3A2014" }

  after { WebMock.reset! }

  def json_res(status, body, headers = {})
    { status: status, headers: { "Content-Type" => "application/json" }.merge(headers), body: JSON.generate(body) }
  end

  describe "#get" do
    it "returns the parsed value of a stored key" do
      stub = stub_request(:get, object_url)
        .with(headers: { "Accept" => "application/json" })
        .to_return(status: 200, body: '{"key":"ISO 19115-1:2014"}')
      expect(adapter.get("ISO 19115-1:2014")).to eq({ "key" => "ISO 19115-1:2014" })
      assert_requested stub
    end

    it "answers nil for a 404 (a definitive miss)" do
      stub_request(:get, object_url).to_return(status: 404, body: "")
      expect(adapter.get("ISO 19115-1:2014")).to be_nil
    end

    it "sends If-None-Match and answers nil on 304" do
      stub = stub_request(:get, object_url)
        .with(headers: { "If-None-Match" => '"sha256:aa"' })
        .to_return(status: 304, body: "")
      expect(adapter.get("ISO 19115-1:2014", if_changed: "sha256:aa")).to be_nil
      assert_requested stub
    end
  end

  describe "#digest" do
    it "reads the digest from the HEAD ETag" do
      stub_request(:head, object_url).to_return(status: 200, headers: { "ETag" => '"sha256:abc"' })
      expect(adapter.digest("ISO 19115-1:2014")).to eq("sha256:abc")
    end

    it "answers nil for an unknown key" do
      stub_request(:head, object_url).to_return(status: 404)
      expect(adapter.digest("ISO 19115-1:2014")).to be_nil
      expect(adapter.exists?("ISO 19115-1:2014")).to be(false)
    end
  end

  describe "#put" do
    it "stores the value with the admin bearer token and returns the digest" do
      value = { "key" => "k" }
      stub = stub_request(:put, object_url)
        .with(headers: { "Authorization" => "Bearer secret", "Content-Type" => "application/json" },
              body: JSON.generate(value))
        .to_return(status: 201, headers: { "ETag" => '"sha256:new"' }, body: '{"digest":"sha256:new"}')
      expect(adapter.put("ISO 19115-1:2014", value)).to eq("sha256:new")
      assert_requested stub
    end

    it "sends no Authorization header without a token" do
      plain = described_class.new(base: base)
      stub = stub_request(:put, object_url)
        .with { |request| !request.headers.key?("Authorization") }
        .to_return(status: 200, body: "")
      expect(plain.put("ISO 19115-1:2014", { "k" => 1 })).to eq(Lutaml::Store::Protocol.digest({ "k" => 1 }))
      assert_requested stub
    end
  end

  describe "#put_if_unchanged" do
    it "sends If-Match with the expected digest" do
      stub = stub_request(:put, object_url)
        .with(headers: { "If-Match" => '"sha256:old"' })
        .to_return(status: 200, headers: { "ETag" => '"sha256:new"' }, body: "")
      expect(adapter.put_if_unchanged("ISO 19115-1:2014", { "k" => 2 }, "sha256:old")).to eq("sha256:new")
      assert_requested stub
    end

    it "sends If-None-Match: * when the expected digest is nil" do
      stub = stub_request(:put, object_url)
        .with(headers: { "If-None-Match" => "*" })
        .to_return(status: 201, headers: { "ETag" => '"sha256:new"' }, body: "")
      expect(adapter.put_if_unchanged("ISO 19115-1:2014", { "k" => 2 }, nil)).to eq("sha256:new")
      assert_requested stub
    end

    it "raises the protocol ConflictError on a 412" do
      stub_request(:put, object_url).with(headers: { "If-Match" => '"sha256:old"' })
                                    .to_return(status: 412, body: '{"title":"Precondition Failed"}')
      expect { adapter.put_if_unchanged("ISO 19115-1:2014", { "k" => 2 }, "sha256:old") }
        .to raise_error(Lutaml::Store::Protocol::ConflictError)
    end

    it "treats set without if_unchanged as an unconditional put" do
      stub = stub_request(:put, object_url)
        .with { |request| !request.headers.key?("If-Match") && !request.headers.key?("If-None-Match") }
        .to_return(status: 200, headers: { "ETag" => '"sha256:new"' }, body: "")
      expect(adapter.set("ISO 19115-1:2014", { "k" => 3 })).to eq("sha256:new")
      assert_requested stub
    end

    it "treats set with if_unchanged as a conditional put" do
      stub = stub_request(:put, object_url)
        .with(headers: { "If-Match" => '"sha256:old"' })
        .to_return(status: 200, headers: { "ETag" => '"sha256:new"' }, body: "")
      expect(adapter.set("ISO 19115-1:2014", { "k" => 3 }, if_unchanged: "sha256:old")).to eq("sha256:new")
      assert_requested stub
    end
  end

  describe "#delete" do
    it "answers true on 204 and false on 404" do
      stub_request(:delete, object_url)
        .with(headers: { "Authorization" => "Bearer secret" })
        .to_return(status: 204, body: "")
      expect(adapter.delete("ISO 19115-1:2014")).to be(true)

      stub_request(:delete, object_url).to_return(status: 404, body: "")
      expect(adapter.delete("ISO 19115-1:2014")).to be(false)
    end

    it "sends If-Match and raises ConflictError on 412" do
      stub = stub_request(:delete, object_url)
        .with(headers: { "If-Match" => '"sha256:old"' })
        .to_return(status: 412, body: "")
      expect { adapter.delete("ISO 19115-1:2014", if_match: "sha256:old") }
        .to raise_error(Lutaml::Store::Protocol::ConflictError)
      assert_requested stub
    end
  end

  describe "#journal" do
    let(:journal_url) { "#{base}/v3/store/journal" }

    it "parses the NDJSON records into JournalEntry objects" do
      body = <<~NDJSON
        {"seq":1,"key":null,"digest":null,"op":"generation","generation":1}
        {"seq":2,"key":"RFC 8446","digest":"sha256:aa","op":"put","generation":1}
        {"seq":3,"key":"RFC 8446","digest":null,"op":"delete","generation":1}
      NDJSON
      stub = stub_request(:get, journal_url).with(query: { "since" => "0" })
        .to_return(status: 200, headers: { "Content-Type" => "application/x-ndjson" }, body: body)
      entries = adapter.journal(since: 0)
      expect(entries.map(&:seq)).to eq([1, 2, 3])
      expect(entries.map(&:op)).to eq(%w[generation put delete])
      expect(entries[1].digest).to eq("sha256:aa")
      expect(entries[2]).to be_delete
      assert_requested stub
    end

    it "follows the Link: rel=next header across pages" do
      first = '{"seq":1,"key":"a","digest":"sha256:aa","op":"put","generation":1}' + "\n"
      second = '{"seq":2,"key":"b","digest":"sha256:bb","op":"put","generation":1}' + "\n"
      stub_request(:get, journal_url).with(query: { "since" => "0" })
        .to_return(status: 200, headers: { "Link" => '</v3/store/journal?since=1&limit=1000>; rel="next"' }, body: first)
      stub_request(:get, journal_url).with(query: { "since" => "1" })
        .to_return(status: 200, body: second)
      expect(adapter.journal(since: 0).map(&:seq)).to eq([1, 2])
    end

    it "answers an empty list when nothing is newer" do
      stub_request(:get, journal_url).with(query: { "since" => "7" }).to_return(status: 200, body: "")
      expect(adapter.journal(since: 7)).to eq([])
    end
  end

  describe "#state, #generation, #head_seq" do
    it "reads the generation epoch and journal head" do
      stub_request(:get, "#{base}/v3/store/generation")
        .to_return(status: 200, body: '{"generation":2,"head_seq":42}')
      expect(adapter.state).to eq({ "generation" => 2, "head_seq" => 42 })
      expect(adapter.generation).to eq(2)
      expect(adapter.head_seq).to eq(42)
    end
  end

  describe "#key_digests and #keys" do
    let(:keys_url) { "#{base}/v3/store/keys" }

    it "walks the listing across next_cursor pages" do
      stub_request(:get, keys_url).with(query: { "limit" => "10000" })
        .to_return(status: 200, body: JSON.generate(
          "items" => [{ "key" => "a", "digest" => "sha256:aa" }], "next_cursor" => "c1",
        ))
      stub_request(:get, keys_url).with(query: { "cursor" => "c1", "limit" => "10000" })
        .to_return(status: 200, body: JSON.generate(
          "items" => [{ "key" => "b", "digest" => "sha256:bb" }], "next_cursor" => nil,
        ))
      expect(adapter.key_digests).to eq([
        { "key" => "a", "digest" => "sha256:aa" },
        { "key" => "b", "digest" => "sha256:bb" },
      ])
      expect(adapter.keys).to eq(%w[a b])
    end
  end

  describe "errors and retries" do
    it "raises Error with the status on a non-2xx it does not treat as a result" do
      stub_request(:get, object_url).to_return(status: 500, body: "Internal server error: boom")
      expect { adapter.get("ISO 19115-1:2014") }
        .to raise_error(Relaton::Store::Error) { |e| expect(e.status).to eq(500) }
    end

    it "reads the problem detail into the error message" do
      stub_request(:get, object_url).to_return(status: 422, body: '{"title":"Unprocessable Content","detail":"cursor is not a valid token"}')
      expect { adapter.get("ISO 19115-1:2014") }
        .to raise_error(Relaton::Store::Error, /cursor is not a valid token/)
    end

    it "retries a transient 503 on a GET" do
      stub = stub_request(:get, object_url)
        .to_return({ status: 503, headers: { "Retry-After" => "0.01" }, body: "" },
                   { status: 200, body: '{"ok":true}' })
      expect(adapter.get("ISO 19115-1:2014")).to eq({ "ok" => true })
      assert_requested stub, times: 2
    end
  end
end
