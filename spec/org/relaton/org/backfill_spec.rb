# frozen_string_literal: true

require "tmpdir"

# One convention for the validity of an inferred status (the critique's D8): a
# record whose inferred assignment states no valid.from gains the fetch time of
# the source it was read from.
RSpec.describe Relaton::Org::Backfill do
  it "fills valid.from on an inferred status from the fetch time of the " \
     "record's source" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "nshc.yaml"), <<~YAML)
        ---
        id: https://relaton.org/units/iho/nshc
        generated_by:
          relaton: 3.1.24
          parser: hand-built
          at: '2026-12-06T07:37:15Z'
        sdo:
          ref: https://iho.int
          name: International Hydrographic Organization
          abbreviation: IHO
        kind:
          scheme: iho
          concept: Regional Hydrographic Commission
          shared: regional-commission
          duration: standing
        identifiers:
        - scheme: iho-abbreviation
          notation: NSHC
          canonical: true
        names:
        - language: en
          text: North Sea Hydrographic Commission
        status:
        - status: active
          source:
            feed: iho-web
            page: https://iho.int/en/north-sea-hc
            at: '2026-12-06T07:37:15Z'
            sha256: ea05884d25360cb72472cd041cabcf1ec6d36fa2b83386b630daed71ef1c3cf0
          certainty: inferred
        sources:
        - feed: iho-web
          page: https://iho.int/en/north-sea-hc
          at: '2026-12-06T07:37:15Z'
          sha256: ea05884d25360cb72472cd041cabcf1ec6d36fa2b83386b630daed71ef1c3cf0
        - feed: iho-web
          page: https://iho.int/en/rhcs
          at: '2026-12-06T07:32:39Z'
          sha256: 62cebbcff6ab5d106e15d6e9e654b4fbb90f52e69046f0188b4358c4ce5058d1
      YAML

      result = described_class.run(dir)

      expect(result.records).to eq(1)
      expect(result.assignments).to eq(1)
      unit = Relaton::Org::Unit.from_yaml(
        File.read(File.join(dir, "nshc.yaml"), encoding: "UTF-8"),
      )
      expect(unit.status.first.valid.from).to eq("2026-12-06T07:37:15Z")
      expect(unit.status.first.valid.to).to be_nil
      expect(unit.diagnostics).to be_empty
    end
  end

  it "leaves an inferred status that already states a valid.from" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "iho.yaml"), <<~YAML)
        ---
        id: https://relaton.org/units/iho/nshc
        status:
        - status: active
          certainty: inferred
          valid:
            from: '2026-12-05'
        sources:
        - feed: iho-web
          at: '2026-12-06T07:37:15Z'
      YAML

      result = described_class.run(dir)

      expect(result.records).to eq(0)
      unit = Relaton::Org::Unit.from_yaml(
        File.read(File.join(dir, "iho.yaml"), encoding: "UTF-8"),
      )
      expect(unit.status.first.valid.from).to eq("2026-12-05")
    end
  end

  it "leaves a record that states no source time" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "iho.yaml"), <<~YAML)
        ---
        id: https://relaton.org/units/iho/nshc
        status:
        - status: active
          certainty: inferred
      YAML

      expect(described_class.run(dir).assignments).to eq(0)
      unit = Relaton::Org::Unit.from_yaml(
        File.read(File.join(dir, "iho.yaml"), encoding: "UTF-8"),
      )
      expect(unit.status.first.valid).to be_nil
    end
  end
end
