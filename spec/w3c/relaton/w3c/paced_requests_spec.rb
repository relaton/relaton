require "spec_helper"
require "relaton/w3c/data_fetcher"

RSpec.describe Relaton::W3c::PacedRequests do
  let(:pacer) { Relaton::Core::Pacer.new(gap: 0) }
  let(:stubs) { Faraday::Adapter::Test::Stubs.new }
  let(:connection) do
    Faraday.new do |conn|
      conn.use described_class
      conn.adapter :test, stubs
    end
  end

  around do |example|
    original = Relaton::W3c::SafeRealize.pacer
    Relaton::W3c::SafeRealize.pacer = pacer
    example.run
  ensure
    Relaton::W3c::SafeRealize.pacer = original
  end

  it "takes one pacer slot for each HTTP request" do
    stubs.get("/specifications") { [200, {}, "{}"] }
    2.times { connection.get("/specifications") }

    expect(pacer.requests).to eq 2
  end
end

RSpec.describe Relaton::W3c::DataFetcher do
  describe "#pace_upstream_requests" do
    subject(:fetcher) { described_class.new(Dir.mktmpdir, "yaml") }

    let(:hal) { double("hal", connection: Faraday.new) }

    before { allow(W3cApi::Hal).to receive(:instance).and_return(hal) }

    it "adds PacedRequests to the w3c_api connection once" do
      2.times { fetcher.send(:pace_upstream_requests) }

      handlers = hal.connection.builder.handlers
      expect(handlers.count(Relaton::W3c::PacedRequests)).to eq 1
    end

    it "rebuilds a connection that already served a request" do
      locked = Faraday.new
      locked.builder.lock!
      fresh = Faraday.new
      allow(hal).to receive(:connection).and_return(locked, locked, fresh)
      allow(hal).to receive(:configure_retry)

      fetcher.send(:pace_upstream_requests)

      expect(hal).to have_received(:configure_retry).with({})
      expect(fresh.builder.handlers).to include Relaton::W3c::PacedRequests
    end
  end
end
