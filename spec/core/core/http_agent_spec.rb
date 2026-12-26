# frozen_string_literal: true

require "webmock/rspec"
require "relaton/core/http_agent"

RSpec.describe Relaton::Core::HttpAgent do
  before do
    WebMock.enable!
    WebMock.disable_net_connect!
  end
  after { WebMock.reset! }

  let(:agent) { described_class.new }

  describe "#get" do
    it "answers an HttpPage with the body, status and final URI" do
      stub_request(:get, "https://example.com/page")
        .to_return(status: 200, body: "<html><body><p>hi</p></body></html>")

      page = agent.get("https://example.com/page")
      expect(page).to be_a Relaton::Core::HttpPage
      expect(page.status).to eq "200"
      expect(page.code).to eq "200"
      expect(page.uri.to_s).to eq "https://example.com/page"
      expect(page.xpath("//p").first.text).to eq "hi"
    end

    it "follows redirects and records the final URI" do
      stub_request(:get, "https://example.com/old")
        .to_return(status: 301, headers: { "Location" => "/new" })
      stub_request(:get, "https://example.com/new").to_return(status: 200, body: "ok")

      page = agent.get("https://example.com/old")
      expect(page.body).to eq "ok"
      expect(page.uri.to_s).to eq "https://example.com/new"
    end

    it "reads an HTML-escaped Location header as &" do
      stub_request(:get, "https://example.com/apex")
        .to_return(status: 302, headers: { "Location" => "https://example.com/f?a=1&#38;b=2" })
      stub_request(:get, "https://example.com/f?a=1&b=2").to_return(status: 200, body: "ok")

      expect(agent.get("https://example.com/apex").body).to eq "ok"
    end

    it "raises HttpError carrying the status and page on a 4xx/5xx" do
      stub_request(:get, "https://example.com/missing").to_return(status: 404, body: "gone")

      expect { agent.get("https://example.com/missing") }
        .to raise_error(Relaton::Core::HttpError) do |error|
          expect(error.response_code).to eq "404"
          expect(error.page.body).to eq "gone"
        end
    end

    it "sends the aliased User-Agent" do
      stub_request(:get, "https://example.com/ua")
        .with(headers: { "User-Agent" => described_class::USER_AGENTS["Mac Safari"] })
        .to_return(status: 200, body: "ok")
      agent.user_agent_alias = "Mac Safari"

      expect(agent.get("https://example.com/ua").body).to eq "ok"
    end

    it "sends the request headers the caller set" do
      stub_request(:get, "https://example.com/h")
        .with(headers: { "Referer" => "https://example.com/from" })
        .to_return(status: 200, body: "ok")
      agent.request_headers = { "Referer" => "https://example.com/from" }

      expect(agent.get("https://example.com/h").body).to eq "ok"
    end

    it "decodes a page whose declared charset is not UTF-8" do
      body = "<html><head><meta http-equiv=\"Content-Type\" " \
             "content=\"text/html; charset=iso-8859-1\"></head>" \
             "<body>caf\xE9</body></html>".b
      stub_request(:get, "https://example.com/latin").to_return(status: 200, body: body)

      page = agent.get("https://example.com/latin")
      expect(page.body).to be_valid_encoding
      expect(page.body).to include "café"
    end
  end

  describe "#post" do
    it "sends a Hash body as an url-encoded form" do
      stub_request(:post, "https://example.com/form")
        .with(body: "a=1&b=two+words",
              headers: { "Content-Type" => "application/x-www-form-urlencoded" })
        .to_return(status: 200, body: "ok")

      expect(agent.post("https://example.com/form", a: 1, b: "two words").body).to eq "ok"
    end

    it "turns a 302 after a POST into a GET without the body" do
      stub_request(:post, "https://example.com/submit")
        .to_return(status: 302, headers: { "Location" => "https://example.com/result" })
      stub_request(:get, "https://example.com/result").to_return(status: 200, body: "done")

      page = agent.post("https://example.com/submit", "x=1")
      expect(page.body).to eq "done"
      expect(page.uri.to_s).to eq "https://example.com/result"
      expect(WebMock).to have_requested(:get, "https://example.com/result")
    end
  end

  # relaton#931: Mechanize kept a cookie jar, so a request after an answer
  # that set a session cookie stayed in that session. Every flow whose server
  # keeps the list in a server-side session (JIS Webdesk, relaton#927) relies
  # on it; the jar is host-only and belongs to the agent.
  describe "the cookie jar (relaton#931)" do
    it "sends the cookie an answer set on the next request to that host" do
      stub_request(:post, "https://webdesk.example.com/search")
        .to_return(status: 200, body: "ok",
                   headers: { "Set-Cookie" => "PHPSESSID=s3ss; path=/; HttpOnly" })
      stub_request(:get, "https://webdesk.example.com/list")
        .with(headers: { "Cookie" => "PHPSESSID=s3ss" })
        .to_return(status: 200, body: "list")

      agent.post("https://webdesk.example.com/search", "a=1")

      expect(agent.get("https://webdesk.example.com/list").body).to eq "list"
    end

    it "keeps every cookie an answer sets, and every answer's cookies" do
      stub_request(:get, "https://example.com/a")
        .to_return(status: 200, body: "ok",
                   headers: { "Set-Cookie" => ["a=1; path=/", "b=2; path=/"] })
      stub_request(:get, "https://example.com/b")
        .to_return(status: 200, body: "ok", headers: { "Set-Cookie" => "c=3; path=/" })
      stub_request(:get, "https://example.com/c")
        .with(headers: { "Cookie" => "a=1; b=2; c=3" })
        .to_return(status: 200, body: "ok")

      agent.get("https://example.com/a")
      agent.get("https://example.com/b")

      expect(agent.get("https://example.com/c").body).to eq "ok"
    end

    it "never sends a cookie to another host" do
      stub_request(:get, "https://example.com/a")
        .to_return(status: 200, body: "ok", headers: { "Set-Cookie" => "a=1; path=/" })
      stub_request(:get, "https://other.example.org/b").to_return(status: 200, body: "ok")

      agent.get("https://example.com/a")
      agent.get("https://other.example.org/b")

      expect(a_request(:get, "https://other.example.org/b")
        .with(headers: { "Cookie" => "a=1" })).not_to have_been_made
    end

    it "keeps the jar per agent instance" do
      stub_request(:get, "https://example.com/a")
        .to_return(status: 200, body: "ok", headers: { "Set-Cookie" => "a=1; path=/" })
      stub_request(:get, "https://example.com/b").to_return(status: 200, body: "ok")

      agent.get("https://example.com/a")
      described_class.new.get("https://example.com/b")

      expect(agent.cookies).to eq("example.com" => { "a" => "1" })
      expect(a_request(:get, "https://example.com/b")
        .with(headers: { "Cookie" => "a=1" })).not_to have_been_made
    end

    it "lets a caller's own Cookie header win over the jar" do
      stub_request(:get, "https://example.com/a")
        .to_return(status: 200, body: "ok", headers: { "Set-Cookie" => "a=1; path=/" })
      stub_request(:get, "https://example.com/b")
        .with(headers: { "Cookie" => "mine=1" })
        .to_return(status: 200, body: "ok")

      agent.get("https://example.com/a")
      agent.request_headers = { "Cookie" => "mine=1" }

      expect(agent.get("https://example.com/b").body).to eq "ok"
    end

    it "clears a cookie an answer sets empty" do
      stub_request(:get, "https://example.com/a")
        .to_return(status: 200, body: "ok", headers: { "Set-Cookie" => "a=1; path=/" })
      stub_request(:get, "https://example.com/out")
        .to_return(status: 200, body: "ok", headers: { "Set-Cookie" => "a=; Max-Age=0" })

      agent.get("https://example.com/a")
      agent.get("https://example.com/out")

      expect(agent.cookies).to eq("example.com" => {})
    end
  end
end

RSpec.describe Relaton::Core::HttpPage do
  let(:html) do
    <<~HTML
      <html><body>
        <p class="row"><a href="first">one</a><a href="second">two</a></p>
        <p class="row"><a class="c" href="x">x</a><a class="c" href="y">y</a></p>
      </body></html>
    HTML
  end
  subject(:page) { described_class.new(html, uri: "https://example.com/doc") }

  it "answers xpath results in document order" do
    expect(page.xpath('//a[@class="c"]').map { |a| a["href"] }).to eq %w[x y]
  end

  it "answers the first document-order match from at_xpath" do
    expect(page.at_xpath('//a[@class="c"]')["href"]).to eq "x"
  end

  it "answers nested node queries in document order too" do
    node = page.at_xpath("//p")
    expect(node.xpath(".//a[@href]").map { |a| a["href"] }).to eq %w[first second]
  end

  it "finds nodes by XPath or CSS" do
    expect(page.at("//a[@href='second']").text).to eq "two"
    expect(page.at_css("a.c")["href"]).to eq "x"
    expect(page.css("a.c").map { |a| a["href"] }).to eq %w[x y]
    expect(page.search("//a").size).to eq 4
  end

  it "exposes the parsed body and its text concatenation" do
    expect(page.text.gsub(/\s+/, "")).to eq "onetwoxy"
    expect(page.content).to eq html
  end
end
