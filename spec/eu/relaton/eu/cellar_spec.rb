describe Relaton::Eu::Cellar do
  describe "#each_celex_row" do
    def row(celex)
      { "celex" => { "value" => celex } }
    end

    def stub_lookup
      @lookups = []
      lookup = lambda do |celexes|
        @lookups << celexes
        yield(celexes).map { |celex| row celex }
      end
      stub_request(:get, /#{Regexp.escape described_class::URL}/o)
        .to_return { |req| CellarStub.response(req, lookup: lookup) }
    end

    def read(celexes)
      rows = []
      subject.each_celex_row(celexes) { |found| rows << found }
      rows.map { |found| found.dig("celex", "value") }
    end

    it "asks for typed CELEX strings" do
      stub_lookup { |asked| asked }
      read %w[32021D1075 32021D0512]
      values = 'VALUES ?celex { "32021D1075"^^xsd:string ' \
               '"32021D0512"^^xsd:string }'
      expect(a_request(:get, /VALUES/).with do |req|
        URI.decode_www_form(req.uri.query).to_h.fetch("query").include? values
      end).to have_been_made.once
    end

    it "splits a long list into requests of 50 numbers" do
      celexes = Array.new(120) { |number| format("32021R%04d", number) }
      stub_lookup { |asked| asked }
      expect(read(celexes)).to eq celexes
      expect(@lookups.map(&:size)).to eq [50, 50, 20]
    end

    it "asks again only for the numbers not found, and joins the answers" do
      answers = [%w[32021R0002], [], %w[32021R0001]]
      stub_lookup { answers.shift }
      both = %w[32021R0001 32021R0002]
      expect(read(both)).to eq both
      expect(@lookups).to eq [both, %w[32021R0001], %w[32021R0001]]
    end

    it "gives each found row after 20 attempts when a number is not found" do
      stub_lookup { |asked| asked & %w[32021R0001] }
      expect(read(%w[32021R0001 32099R9999])).to eq %w[32021R0001]
      expect(@lookups.size).to eq 20
    end

    it "sends no request for an empty list" do
      stub_lookup { [] }
      expect(read([])).to be_empty
      expect(@lookups).to be_empty
    end

    it "accepts each form of a CELEX number in the data" do
      celexes = %w[31959D0817(02) 31961D0410P0747 31962D0225P1314A
                   31963D0001P0002/03]
      stub_lookup { |asked| asked }
      expect(read(celexes)).to eq celexes
    end

    ["", "32021D1075\" } #", "32021D1075\n", "32021D1075\\"].each do |celex|
      it "refuses #{celex.inspect} before a request" do
        stub_lookup { [] }
        expect { read ["32021D0512", celex] }
          .to raise_error ArgumentError, /CELEX/
        expect(@lookups).to be_empty
      end
    end
  end
end
