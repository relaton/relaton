# frozen_string_literal: true

# The resolver of a unit reference (relaton/relaton#680): the reference a
# bibliographic subdivision carries is answered by the query surface over the
# register. The lookup is qualified by the scheme; a dated reference answers
# the unit the register's records state is current then, so a designation a
# body reuses across periods answers the record current at the date.
RSpec.describe Relaton::Org::Resolver do
  subject(:resolver) { described_class.new(query) }

  let(:query) { Relaton::Org::Query.new(Relaton::Org::Index.load(dir)) }
  let(:register) { register_cases }
  let(:dir) { @dir }

  before do
    @dir = Dir.mktmpdir("relaton-org-resolver")
    register.each do |name, yaml|
      File.write(File.join(@dir, "#{name}.yaml"), yaml)
    end
  end

  after { FileUtils.remove_entry(@dir) }

  def reference(scheme:, notation:, at: nil)
    Relaton::Org::Unit::UnitRef.new(scheme: scheme, notation: notation, at: at)
  end

  describe "a scheme-qualified identifier" do
    it "answers the unit the ISO reference names" do
      unit = resolver.resolve(
        reference(scheme: "iso-reference", notation: "ISO/TC 1"),
      )

      expect(unit).to be_a(Relaton::Org::Unit)
      expect(unit.id).to eq("https://relaton.org/units/iso/45432")
    end

    it "answers one unit of two records where two registers hold it" do
      unit = resolver.resolve(
        reference(scheme: "iso-reference", notation: "ISO/IEC JTC 1"),
      )

      expect(unit.id).to eq("https://relaton.org/units/iso/45020")
      expect(query.records_of("ISO/IEC JTC 1", scheme: "iso-reference")
        .map(&:id)).to contain_exactly(
          "https://relaton.org/units/iso/45020",
          "https://relaton.org/units/iec/3387",
        )
    end
  end

  describe "a reference the register does not answer" do
    it "raises an error naming the notation where no unit states it" do
      expect do
        resolver.resolve(
          reference(scheme: "iso-reference", notation: "ISO/TC 999"),
        )
      end.to raise_error(described_class::Unresolved,
                         /iso-reference ISO\/TC 999 names no unit/)
    end

    it "carries the candidates where several units share the notation" do
      expect do
        resolver.resolve(reference(scheme: "itu-r-wp", notation: "WP 6B"))
      end.to raise_error(described_class::Unresolved) do |error|
        expect(error.candidates).to contain_exactly(
          "https://relaton.org/units/itu-r/wp-6b-2019",
          "https://relaton.org/units/itu-r/wp-6b-2023",
        )
      end
    end

    it "raises an error where the reference states no notation" do
      expect do
        resolver.resolve(reference(scheme: "iso-reference", notation: nil))
      end.to raise_error(described_class::Unresolved, /no notation is stated/)
    end

    it "raises an error where the unit at the date states another scheme" do
      expect do
        resolver.resolve(
          reference(scheme: "iec-reference", notation: "WP 6B",
                    at: "2024-01-01"),
        )
      end.to raise_error(described_class::Unresolved, /names no unit/)
    end
  end

  describe "a designation reused across periods" do
    it "answers the record current before the designation moves" do
      unit = resolver.resolve(
        reference(scheme: "itu-r-wp", notation: "WP 6B", at: "2020-01-01"),
      )

      expect(unit.id).to eq("https://relaton.org/units/itu-r/wp-6b-2019")
    end

    it "answers the record current in the later period" do
      unit = resolver.resolve(
        reference(scheme: "itu-r-wp", notation: "WP 6B", at: "2024-01-01"),
      )

      expect(unit.id).to eq("https://relaton.org/units/itu-r/wp-6b-2023")
    end
  end

  describe "#name_at (dated name resolution, relaton#680)" do
    let(:renamed_unit_yaml) do
      <<~YAML
        id: https://relaton.org/units/bipm/cctf
        sdo:
          ref: https://www.bipm.org
          name: BIPM
        kind:
          scheme: bipm
          concept: Consultative Committee
          shared: consultative-committee
          duration: standing
        identifiers:
          - scheme: bipm-cc
            notation: CCTF
            canonical: true
            valid:
              from: "1997-01-01"
          - scheme: bipm-cc
            notation: CCDS
            valid:
              to: "1996-12-31"
        names:
          - language: en
            text: Consultative Committee for the Definition of the Second
            valid:
              to: "1996-12-31"
          - language: fr
            text: "Comité consultatif pour la définition de la seconde"
            valid:
              to: "1996-12-31"
          - language: en
            text: Consultative Committee for Time and Frequency
            valid:
              from: "1997-01-01"
          - language: fr
            text: "Comité consultatif du temps et des fréquences"
            valid:
              from: "1997-01-01"
        status:
          - status: active
            certainty: stated
      YAML
    end

    before do
      File.write(File.join(@dir, "bipm-cctf.yaml"), renamed_unit_yaml)
    end

    it "returns the historical name before a renaming date" do
      ref = reference(scheme: "bipm-cc", notation: "CCTF")
      expect(resolver.name_at(ref, at: "1995-06-01", language: "en"))
        .to eq("Consultative Committee for the Definition of the Second")
      expect(resolver.name_at(ref, at: "1995-06-01", language: "fr"))
        .to eq("Comité consultatif pour la définition de la seconde")
    end

    it "returns the new name after the renaming date" do
      ref = reference(scheme: "bipm-cc", notation: "CCTF")
      expect(resolver.name_at(ref, at: "2020-01-01", language: "en"))
        .to eq("Consultative Committee for Time and Frequency")
      expect(resolver.name_at(ref, at: "2020-01-01", language: "fr"))
        .to eq("Comité consultatif du temps et des fréquences")
    end
  end
end
