require "relaton/core"

describe Relaton::Core::DateParser do
  include Relaton::Core::DateParser

  describe "#parse_date" do
    it "parses 'February 2012'" do
      expect(parse_date("February 2012")).to eq "2012-02"
    end

    it "parses 'February 11, 2012'" do
      expect(parse_date("February 11, 2012")).to eq "2012-02-11"
    end

    it "parses '2012-02-03'" do
      expect(parse_date("2012-02-03")).to eq "2012-02-03"
    end

    it "parses '2012-2-3'" do
      expect(parse_date("2012-2-3")).to eq "2012-02-03"
    end

    it "parses '2012-02'" do
      expect(parse_date("2012-02")).to eq "2012-02"
    end

    it "parses '2012-2'" do
      expect(parse_date("2012-2")).to eq "2012-02"
    end

    it "parses '2012'" do
      expect(parse_date("2012")).to eq "2012"
    end

    it "falls back to the year for free-text dates such as 'circa 2000'" do
      expect(parse_date("circa 2000")).to eq "2000"
      expect(parse_date("circa 2000", str: false)).to eq Date.new(2000, 1, 1)
      expect(parse_date("presumably published 1998")).to eq "1998"
      expect { parse_date("circa 2000") }.not_to raise_error
    end

    it "matches month names only on a word boundary and keeps abbreviations" do
      expect(parse_date("Feb 2012")).to eq "2012-02"
      expect(parse_date("february 11, 2012")).to eq "2012-02-11"
      expect(parse_date("dismay 2000")).to eq "2000"
      expect(parse_date("uncirca 2000")).to eq "2000"
    end
  end
end
