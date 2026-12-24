describe Relaton::Doi::Crossref do
  it "get" do
    expect(Relaton::Doi::Crossref).to receive(:get_by_id).with("10.6028/nist.ir.8245").and_return(:message)
    expect(Relaton::Doi::Parser).to receive(:parse).with(:message).and_return(:bibitem)
    expect(described_class.get("doi:10.6028/nist.ir.8245")).to eq :bibitem
  end

  it "accepts a parsed pubid" do
    require "pubid"
    pubid = Pubid::Doi::Identifier.parse "doi:10.6028/nist.ir.8245"
    expect(described_class).to receive(:get_by_id)
      .with("10.6028/nist.ir.8245").and_return(nil)
    described_class.get(pubid)
  end

  # Relaton::Db keys a DOI with Pubid::Doi, which reads these forms as one
  # DOI; the flavor must answer them alike, or a miss on one form is cached
  # as `not_found` for all of them.
  %w[DOI:10.6028/nist.ir.8245 https://doi.org/10.6028/nist.ir.8245
     http://dx.doi.org/10.6028/nist.ir.8245].each do |ref|
    it "asks Crossref for the DOI itself of #{ref}" do
      expect(described_class).to receive(:get_by_id)
        .with("10.6028/nist.ir.8245").and_return(nil)
      described_class.get(ref)
    end
  end

  context "get_by_id" do
    let(:agent) { instance_double(Relaton::Core::HttpAgent) }

    before do
      allow(described_class).to receive(:agent).and_return(agent)
    end

    it "success" do
      page = double(body: '{"status": "ok", "message": "message"}')
      expect(agent).to receive(:get).with(
        "https://api.crossref.org/works/10.6028%2Fnist.ir.8245",
      ).and_return(page)
      expect(described_class.get_by_id("10.6028/nist.ir.8245")).to eq "message"
    end

    it "not found" do
      error = Relaton::Core::HttpError.new("404", double(body: "Not Found", response: {}))
      expect(agent).to receive(:get).with(
        "https://api.crossref.org/works/10.6028%2Fnist.ir.8245",
      ).and_raise(error)
      expect(described_class.get_by_id("10.6028/nist.ir.8245")).to be_nil
    end

    it "retry 3 times" do
      error_page = double(
        body: "error",
        response: { "x-rate-limit-interval" => 1 },
      )
      error = Relaton::Core::HttpError.new("500", error_page)
      expect(agent).to receive(:get).with(
        "https://api.crossref.org/works/10.6028%2Fnist.ir.8245",
      ).exactly(3).times.and_raise(error)
      expect_any_instance_of(Kernel).to receive(:sleep).with(1)
      expect_any_instance_of(Kernel).to receive(:sleep).with(2)
      expect do
        described_class.get_by_id("10.6028/nist.ir.8245")
      end.to raise_error Relaton::RequestError
    end

    it "still backs off when the response carries no rate-limit headers" do
      # The 429s Crossref actually returned had only Date/Content-Length/
      # Connection. Reading a missing header as 0 would retry with no delay at
      # all, hammering the endpoint that just asked us to slow down.
      error_page = double(body: "", response: {})
      error = Relaton::Core::HttpError.new("429", error_page)
      expect(agent).to receive(:get).with(
        "https://api.crossref.org/works/10.6028%2Fnist.ir.8245",
      ).exactly(3).times.and_raise(error)
      expect_any_instance_of(Kernel).to receive(:sleep).with(1)
      expect_any_instance_of(Kernel).to receive(:sleep).with(2)
      expect do
        described_class.get_by_id("10.6028/nist.ir.8245")
      end.to raise_error Relaton::RequestError
    end
  end
end
