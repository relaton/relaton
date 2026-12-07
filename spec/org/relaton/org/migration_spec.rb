# frozen_string_literal: true

require "tmpdir"

# A unit-to-unit fact is a relation, not a liaison (the critique's D4): BSI's
# mirror committees carry mirror-of inside liaisons, where the liaison scheme
# holds no such value, and the task moves it into relations.
RSpec.describe Relaton::Org::Migration do
  it "moves a mirror-of liaison into relations and leaves the other liaisons" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "b-540-8.yaml"), <<~YAML)
        ---
        id: https://relaton.org/units/bsi/b-540-8
        liaisons:
        - target:
            scheme: iso-reference
            notation: ISO/TC 163
          type: mirror-of
        - target:
            scheme: bsi-committee-reference
            notation: GEL/9
          type: committee
      YAML

      result = described_class.run(dir)

      expect(result.records).to eq(1)
      expect(result.relations).to eq(1)
      unit = Relaton::Org::Unit.from_yaml(
        File.read(File.join(dir, "b-540-8.yaml"), encoding: "UTF-8"),
      )
      expect(unit.liaisons.map(&:type)).to eq(["committee"])
      expect(unit.relations.map do |relation|
        [relation.type, relation.unit.scheme, relation.unit.notation]
      end).to eq([["mirror-of", "iso-reference", "ISO/TC 163"]])
      expect(unit.relations.first.organization).to be_nil
    end
  end

  it "moves nothing where no liaison states a document function" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "b-540-8.yaml"), <<~YAML)
        ---
        id: https://relaton.org/units/bsi/b-540-8
        liaisons:
        - target:
            scheme: bsi-committee-reference
            notation: GEL/9
          type: committee
      YAML

      expect(described_class.run(dir).records).to eq(0)
    end
  end
end
