# frozen_string_literal: true

require "tmpdir"

# The provenance of a record's facts is per fact where the record states one
# source (the critique's D5): a record whose sources hold one entry stamps
# every fact with it, and a record that carries several sources names no
# fact's source, because which fact rested on which reading is not stated.
RSpec.describe Relaton::Org::Provenance do
  let(:single_source_record) do
    <<~YAML
      ---
      id: https://relaton.org/units/bsi/nfe-8
      kind:
        concept: Technical committee
        shared: technical-committee
        duration: standing
      identifiers:
      - scheme: bsi-committee-reference
        notation: NFE/8
        canonical: true
      names:
      - text: Fire detection and fire alarm systems
      status:
      - status: active
        source:
          feed: org-units-research bsi.md
          at: '2026-12-05'
      sources:
      - feed: org-units-research bsi.md
        at: '2026-12-05'
        sha256: 1111111111111111111111111111111111111111111111111111111111111111
    YAML
  end

  it "stamps every unstamped fact of a record that names one source with it" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "nfe-8.yaml"), single_source_record)

      result = described_class.run(dir)

      expect(result.records).to eq(1)
      expect(result.facts).to eq(3)
      expect(result.mixed).to eq(0)
      unit = Relaton::Org::Unit.from_yaml(
        File.read(File.join(dir, "nfe-8.yaml"), encoding: "UTF-8"),
      )
      expect(unit.kind.source.feed).to eq("org-units-research bsi.md")
      expect(unit.identifiers.first.source.at).to eq("2026-12-05")
      expect(unit.names.first.source.sha256)
        .to eq("1" * 64)
      expect(unit.status.first.source.feed).to eq("org-units-research bsi.md")
    end
  end

  it "leaves a stamped fact as it stands" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "nfe-8.yaml"), single_source_record)
      first = described_class.run(dir)

      expect(described_class.run(dir)).to have_attributes(
        records: 0, facts: 0, mixed: 0,
      )
      expect(first.facts).to eq(3)
    end
  end

  it "leaves a record that carries several sources unstamped and counts it" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "m-1.yaml"), <<~YAML)
        ---
        id: https://relaton.org/units/itu-t/tsag
        names:
        - text: TSAG
        sources:
        - feed: itu-lists
          page: https://www.itu.int/net4/ITU-T/lists/2022-2024
          at: '2026-12-05'
          sha256: 1111111111111111111111111111111111111111111111111111111111111111
        - feed: itu-lists
          page: https://www.itu.int/net4/ITU-T/lists/2025-2028
          at: '2026-12-05'
          sha256: 2222222222222222222222222222222222222222222222222222222222222222
      YAML

      result = described_class.run(dir)

      expect(result.records).to eq(0)
      expect(result.mixed).to eq(1)
      unit = Relaton::Org::Unit.from_yaml(
        File.read(File.join(dir, "m-1.yaml"), encoding: "UTF-8"),
      )
      expect(unit.names.first.source).to be_nil
    end
  end

  it "counts a record whose facts already name a second source as mixed" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "m-2.yaml"), <<~YAML)
        ---
        id: https://relaton.org/units/iho/hssc
        names:
        - text: Hydrographic Services and Standards Committee
          source:
            feed: iho-site
            page: https://iho.int/hssc
            at: '2026-12-06'
            sha256: 2222222222222222222222222222222222222222222222222222222222222222
        sources:
        - feed: relaton-iho data
          at: '2026-12-06'
          sha256: 1111111111111111111111111111111111111111111111111111111111111111
      YAML

      result = described_class.run(dir)

      expect(result.records).to eq(0)
      expect(result.mixed).to eq(1)
    end
  end

  it "stamps nothing where a record names no source" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "x-1.yaml"), <<~YAML)
        ---
        id: https://relaton.org/units/csa/csbc
        names:
        - text: Construction Standards Board Committee
      YAML

      expect(described_class.run(dir)).to have_attributes(
        records: 0, facts: 0, mixed: 0,
      )
    end
  end

  it "treats two entries that state the same reading as one source" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "b-1.yaml"), <<~YAML)
        ---
        id: https://relaton.org/units/bsi/b-1
        names:
        - text: Building
        kind:
          concept: Committee
          shared: technical-committee
          source:
            feed: org-units-research bsi.md
            at: '2026-12-05'
        sources:
        - feed: org-units-research bsi.md
          at: '2026-12-05'
          sha256: 1111111111111111111111111111111111111111111111111111111111111111
      YAML

      result = described_class.run(dir)

      expect(result.records).to eq(1)
      expect(result.facts).to eq(1)
    end
  end
end
