require "relaton/gb/gb_scraper"

RSpec.describe Relaton::Gb::GbScraper  do
  context "the HTTP agent" do
    it "bounds the connect and read timeouts (relaton#977)" do
      Relaton::Context.current.reset(:gb_scraper_agent)
      agent = described_class.agent
      expect(agent.open_timeout).to eq described_class::OPEN_TIMEOUT
      expect(agent.read_timeout).to eq described_class::READ_TIMEOUT
    end
  end

  context "raise error when" do
    before(:each) do
      agent = Relaton::Core::HttpAgent.new
      allow(agent).to receive(:get).and_raise Relaton::Core::HttpError.new("500")
      allow(Relaton::Core::HttpAgent).to receive(:new).and_return agent
      Relaton::Context.current.reset(:gb_scraper_agent)
    end

    it "scrape page" do
      expect { described_class.scrape_page("code") }.
        to raise_error Relaton::RequestError
    end

    it "scrape doc" do
      hit = Relaton::Gb::Hit.new pid: "pid", docref: "ref", scraper: nil
      expect { described_class.scrape_doc(hit) }.
        to raise_error Relaton::RequestError
    end
  end
end
