# frozen_string_literal: true

describe Relaton::Bsi::Bibliography do
  describe ".parse" do
    it "parses a BSI reference into a pubid identifier" do
      expect(described_class.parse("BS EN ISO 8848:2021"))
        .to be_a ::Pubid::Bsi::Identifier
    end

    it "raises when pubid can't parse the reference" do
      expect { described_class.parse("BS NOT A REF !!") }
        .to raise_error Pubid::Errors::ParseError
    end
  end

  describe ".get" do
    # The parse runs before the Algolia search, so no HTTP request is made
    # (WebMock would reject one).
    it "raises for a malformed reference rather than reporting not found" do
      expect { described_class.get("BS NOT A REF !!") }
        .to raise_error Pubid::Errors::ParseError
    end
  end

  describe ".publication_year" do
    it "reads the base document's year" do
      expect(described_class.publication_year("BS EN ISO 8848:2021")).to eq "2021"
    end

    it "reads the base year of a consolidated (amendment) reference" do
      expect(described_class.publication_year("BS 7273-4:2015+A1:2021")).to eq "2015"
    end

    it "reads the base year of an adopted consolidated reference" do
      expect(described_class.publication_year("BS EN ISO 14044:2006+A2:2020")).to eq "2006"
    end

    # `base_document.year` is nil for these two on every pubid; `#root` reaches
    # the dated document.
    it "reads the year of an adopted draft for development" do
      expect(described_class.publication_year("DD ENV ISO 11079:1999")).to eq "1999"
    end

    it "reads the base year of an addendum" do
      expect(described_class.publication_year("BS 449-2:1969 Addendum No. 1:1975")).to eq "1969"
    end

    it "is nil for an undated reference" do
      expect(described_class.publication_year("BS 5266-1")).to be_nil
    end
  end

  describe ".same_reference?" do
    def parse(code) = described_class.parse(code)

    def same?(a, b, **opts)
      described_class.same_reference?(parse(a), parse(b), **opts)
    end

    it "matches the same designator regardless of publication year" do
      expect(same?("BS EN ISO 8848", "BS EN ISO 8848:2022")).to be true
    end

    it "rejects a different part" do
      expect(same?("BS 5266-1", "BS 5266-2")).to be false
    end

    it "treats the amendment year as optional when the query omits it" do
      expect(same?("BS EN ISO 14044:2006+A2", "BS EN ISO 14044:2006+A2:2020"))
        .to be true
    end

    it "rejects a different amendment number" do
      expect(same?("BS 7273-4:2015+A1", "BS 7273-4:2015+A2:2020")).to be false
    end

    it "rejects a different amendment year" do
      expect(same?("BS 7273-4:2015+A1:2020", "BS 7273-4:2015+A1:2021")).to be false
    end

    it "does not match a bare reference against its amended variant" do
      expect(same?("PAS 2031:2019", "PAS 2031:2019+A1:2020")).to be false
    end

    it "matches ExComm against the Expert Commentary long form" do
      expect(same?("BS EN ISO 13485 ExComm", "BS EN ISO 13485 Expert Commentary"))
        .to be true
    end

    it "does not match a plain reference against its Expert Commentary" do
      expect(same?("BS EN ISO 13485", "BS EN ISO 13485 Expert Commentary")).to be false
    end

    it "distinguishes an amendment from a corrigendum of the same number" do
      expect(same?("BS 1234:2015+A1", "BS 1234:2015+C1")).to be false
    end

    it "ignores the Flex version only when skip_rest is set" do
      expect(same?("BSI Flex 0", "BSI Flex 0 v2.0")).to be false
      expect(same?("BSI Flex 0", "BSI Flex 0 v2.0", skip_rest: true)).to be true
    end

    it "matches base documents when drop_amd is set" do
      expect(same?("BS 7273-4", "BS 7273-4:2015+A1:2021", drop_amd: true)).to be true
    end

    it "does not match a specific-amendment query against a different amendment via drop_amd" do
      # query wants +A1; the only hit is +A2. drop_amd reduces the hit to its base,
      # but the query still carries a supplement, so it must not match.
      expect(same?("BS 7273-4:2015+A1", "BS 7273-4:2015+A2:2020", drop_amd: true))
        .to be false
    end

    # pubid 2.0.97 (pubid#912) parses the `(Rnn)` reaffirmation face and models
    # the reaffirmation year as an attribute of the base document, identity-
    # bearing in `matches?`, so a plain query stopped matching the reaffirmed
    # catalogue row (relaton#938). The gemspec floor is older, so these examples
    # run only when the resolved pubid models the attribute.
    context "with a reaffirmed catalogue row" do
      let(:reaffirmation_modelled) do
        described_class.parse("BS 381C SET:1996 (R2002)")
                       .base_document.to_hash.key?("reaffirmation_year")
      rescue StandardError
        false
      end

      it "matches a plain query against its reaffirmed row" do
        skip "pubid does not parse the (Rnn) reaffirmation face" unless reaffirmation_modelled

        expect(same?("BS 381C SET:1996", "BS 381C SET:1996 (R2002)")).to be true
      end

      it "matches the same reaffirmation year" do
        skip "pubid does not parse the (Rnn) reaffirmation face" unless reaffirmation_modelled

        expect(same?("BS 381C SET:1996 (R2002)", "BS 381C SET:1996 (R2002)"))
          .to be true
      end

      it "keeps the reaffirmation year when the query names one" do
        skip "pubid does not parse the (Rnn) reaffirmation face" unless reaffirmation_modelled

        expect(same?("BS 381C SET:1996 (R2002)", "BS 381C SET:1996 (R2012)"))
          .to be false
      end
    end
  end
end
