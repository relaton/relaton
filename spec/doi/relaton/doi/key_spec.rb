# frozen_string_literal: true

# The shared remote cache's key (relaton#910): the server canonicalizes a
# reference with `doiOf`/`canonicalizeRemoteKey` (relaton-api-js,
# `src/remote/keys.ts`), and the request path this builds must name the entry
# that code holds. Every form below is pinned here as it is pinned there.
RSpec.describe Relaton::Doi::Key do
  # One identity, however it is spelled: the request path of each of these is
  # the same, so a miss on one spelling cannot be answered for another.
  describe "the spellings of one DOI" do
    it "folds the scheme, the doi.org URLs and the bare form" do
      %w[doi:10.1002/9781118653128 https://doi.org/10.1002/9781118653128
         http://dx.doi.org/10.1002/9781118653128 10.1002/9781118653128]
        .each { |form| expect(described_class.key(form)).to eq "doi:10.1002/9781118653128" }
    end

    it "is case-insensitive, in the scheme and in the DOI" do
      # A DOI is case-insensitive (DOI Handbook, "DOI name syntax"), so two
      # printings of it are one entry, not one entry and a miss.
      expect(described_class.key("DOI:10.6028/NIST.IR.8245"))
        .to eq "doi:10.6028/nist.ir.8245"
      expect(described_class.key("https://doi.org/10.6028/NIST.IR.8245"))
        .to eq "doi:10.6028/nist.ir.8245"
    end

    it "ignores the surrounding whitespace" do
      expect(described_class.key("  doi:10.1002/9781118653128\n"))
        .to eq "doi:10.1002/9781118653128"
    end

    it "reads `doi: 10.…` as the same DOI as `doi:10.…`" do
      expect(described_class.key("doi: 10.1002/9781118653128"))
        .to eq "doi:10.1002/9781118653128"
    end

    it "ends a URL form at its query and its fragment" do
      expect(described_class.key("https://doi.org/10.1002/9781118653128?ut m=x"))
        .to eq "doi:10.1002/9781118653128"
      expect(described_class.key("https://doi.org/10.1002/9781118653128#f1"))
        .to eq "doi:10.1002/9781118653128"
    end

    it "drops a directory-style trailing slash, which is the URL's" do
      expect(described_class.key("https://doi.org/10.1002/9781118653128/"))
        .to eq "doi:10.1002/9781118653128"
    end

    it "is idempotent: the key of a key is the key" do
      expect(described_class.key("doi:10.1002/9781118653128"))
        .to eq "doi:10.1002/9781118653128"
    end
  end

  # What is not a DOI at all: the ordinary dataset-key case, answered from the
  # dataset alone. Each of these would otherwise name an entry no DOI has.
  describe "what is not a DOI" do
    it "answers nil for a reference of another flavor" do
      expect(described_class.key("ISO 19115-1:2014")).to be_nil
    end

    it "answers nil for a registry directory shorter than 4 digits" do
      expect(described_class.key("10.1/abc")).to be_nil
    end

    it "answers nil for a registry directory longer than 9 digits" do
      expect(described_class.key("10.1234567890/abc")).to be_nil
    end

    it "answers nil without a suffix" do
      expect(described_class.key("10.1002/")).to be_nil
      expect(described_class.key("https://doi.org")).to be_nil
    end

    it "answers nil for a truncated paste, with whitespace in the suffix" do
      expect(described_class.key("10.1002/978111 8653128")).to be_nil
    end

    it "answers nil for a reserved URL character in the suffix" do
      expect(described_class.key('10.1002/9781118653128"')).to be_nil
    end

    it "answers nil for an identifier past the length it will key" do
      expect(described_class.key("10.1002/#{'x' * 600}")).to be_nil
    end

    it "answers nil for an empty reference" do
      expect(described_class.key("")).to be_nil
      expect(described_class.key(nil)).to be_nil
    end
  end

  describe "#doi_of" do
    it "answers the bare identifier, lower-cased" do
      expect(described_class.doi_of("https://doi.org/10.1002/ABC")).to eq "10.1002/abc"
    end
  end
end
