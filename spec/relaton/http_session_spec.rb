# frozen_string_literal: true

require "json"
require "tmpdir"
require "uri"

# Connection reuse and read-only POST retry for the API clients
# (relaton#1010): a local HTTP/1.1 keep-alive server observes the TCP
# connections accepted; the retry cases use WebMock.
RSpec.describe "API connection reuse" do
  include WebMock::API

  let(:base) { "https://api.relaton.org" }

  after do
    WebMock.reset!
    Relaton::Db.reset_configuration!
    Relaton::Db.configure { |c| c.use_api = false }
    Relaton::Core::HttpSession.close_all
  end

  def iso_item(id)
    docid = Relaton::Bib::Docidentifier.new(content: id, type: "ISO",
                                            primary: true)
    Relaton::Iso::ItemData.new(docidentifier: [docid], fetched: Date.today.to_s)
  end

  describe Relaton::ApiClient do
    it "reuses one connection for sequential requests to one host" do
      server = LocalHttpServer.new do |_req|
        [200, { "Content-Type" => "application/json" },
         '{"release":"3.1.75"}']
      end
      begin
        client = described_class.new(host: "http://127.0.0.1:#{server.port}")
        3.times { client.version }
        expect(server.accepts).to eq 1
        expect(server.requests.length).to eq 3
      ensure
        server.close
      end
    end

    it "gives each thread its own connection" do
      server = LocalHttpServer.new do |_req|
        [200, { "Content-Type" => "application/json" }, "{}"]
      end
      begin
        client = described_class.new(host: "http://127.0.0.1:#{server.port}")
        threads = Array.new(2) { Thread.new { client.version } }
        threads.each(&:join)
        expect(server.accepts).to eq 2
      ensure
        server.close
      end
    end

    it "reconnects after a transport failure and answers" do
      calls = 0
      server = LocalHttpServer.new do |_req|
        calls += 1
        if calls == 1
          :drop
        else
          [200, { "Content-Type" => "application/json" },
           '{"release":"3.1.75"}']
        end
      end
      begin
        client = described_class.new(host: "http://127.0.0.1:#{server.port}")
        expect(client.version).to eq("release" => "3.1.75")
        expect(server.accepts).to eq 2
      ensure
        server.close
      end
    end

    it "retries a read-only batch POST on 503 honouring Retry-After" do
      client = described_class.new
      expect(client).to receive(:sleep).with(2.0)
      busy = { status: 503, body: JSON.generate(detail: "busy"),
               headers: { "Content-Type" => "application/problem+json",
                          "Retry-After" => "2" } }
      answer = { status: 200,
                 body: JSON.generate(
                   results: [{ "query" => "ISO 9001:2015",
                               "status" => "found" }],
                   summary: { total: 1, found: 1, not_found: 0 },
                 ),
                 headers: { "Content-Type" => "application/json" } }
      stub = stub_request(:post, "#{base}/v3/documents/batch")
        .to_return(busy, answer)

      out = client.documents_batch ["ISO 9001:2015"]
      expect(out["results"].first["query"]).to eq "ISO 9001:2015"
      assert_requested stub, times: 2
    end

    it "retries a read-only validate POST on 429" do
      client = described_class.new
      expect(client).to receive(:sleep).with(1.0)
      busy = { status: 429, body: JSON.generate(detail: "slow"),
               headers: { "Retry-After" => "1" } }
      answer = { status: 200,
                 body: JSON.generate(summary: { total: 1, ok: 1,
                                                warning: 0, error: 0 },
                                     results: []),
                 headers: { "Content-Type" => "application/json" } }
      stub = stub_request(:post, "#{base}/v3/validate").to_return(busy, answer)

      client.validate(references: ["ISO 9001:2015"])
      assert_requested stub, times: 2
    end

    it "does not retry a 4xx on a read-only POST" do
      client = described_class.new
      stub = stub_request(:post, "#{base}/v3/documents/batch")
        .to_return(status: 400, body: JSON.generate(detail: "bad"),
                   headers: { "Content-Type" => "application/problem+json" })

      expect { client.documents_batch ["q"] }
        .to raise_error(Relaton::ApiClient::Error, /400.*bad/)
      assert_requested stub, times: 1
    end

    it "bounds the retries on a read-only POST" do
      client = described_class.new
      allow(client).to receive(:sleep)
      stub = stub_request(:post, "#{base}/v3/documents/batch")
        .to_return(status: 503, body: JSON.generate(detail: "busy"))

      expect { client.documents_batch ["q"] }
        .to raise_error(Relaton::ApiClient::Error, /503/)
      assert_requested stub, times: 3
    end

    it "does not retry a POST that is not read-only" do
      client = described_class.new
      stub = stub_request(:post, "#{base}/v3/cite")
        .to_return(status: 503, body: JSON.generate(detail: "busy"))

      expect { client.cite(key: "ISO 9001:2015") }
        .to raise_error(Relaton::ApiClient::Error, /503/)
      assert_requested stub, times: 1
    end
  end

  describe Relaton::Db::ApiResolver do
    it "reuses one connection across consecutive fetches in one thread" do
      server = LocalHttpServer.new do |req|
        key = URI.decode_www_form_component req[:target].split("/").last
        [200, { "Content-Type" => "application/yaml" }, iso_item(key).to_yaml]
      end
      begin
        Relaton::Db.configure do |config|
          config.use_api = true
          config.api_host = "http://127.0.0.1:#{server.port}"
        end
        Dir.mktmpdir do |dir|
          db = Relaton::Db.new(File.join(dir, "cache"), nil)
          expect(db.fetch("ISO 9001:2015").docidentifier.first.content)
            .to eq "ISO 9001:2015"
          expect(db.fetch("ISO 14001:2015").docidentifier.first.content)
            .to eq "ISO 14001:2015"
        end
        expect(server.accepts).to eq 1
        expect(server.requests.length).to eq 2
      ensure
        server.close
      end
    end

    it "reconnects after a transport error" do
      calls = 0
      server = LocalHttpServer.new do |_req|
        calls += 1
        if calls == 1
          :drop
        else
          [200, { "Content-Type" => "application/yaml" },
           iso_item("ISO 9001:2015").to_yaml]
        end
      end
      begin
        Relaton::Db.configure do |config|
          config.api_host = "http://127.0.0.1:#{server.port}"
        end
        response = described_class.get("ISO 9001:2015")
        expect(response.code).to eq "200"
        expect(server.accepts).to eq 2
      ensure
        server.close
      end
    end
  end
end
