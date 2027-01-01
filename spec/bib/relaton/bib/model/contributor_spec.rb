describe Relaton::Bib::Contributor::Role do
  let(:vocabulary) do
    path = "../../lib/relaton/org/schemes/functions.yaml"
    YAML.safe_load(File.read(path, encoding: "UTF-8")).fetch("values").keys
  end

  let(:role_values) { described_class.attributes[:type].enum_values }

  it "takes its values from the document-function vocabulary" do
    expect(role_values).to eq vocabulary
  end

  it "keeps the contributor roles the vocabulary lists beside the functions" do
    expect(role_values).to include("author", "editor", "publisher", "realizer",
                                   "printer")
  end

  it "lists realizer without its old spellings" do
    expect(role_values).not_to include("reader", "reazer")
  end

  %w[proposer secretariat drafting-organization printer].each do |type|
    it "loads and round-trips the role #{type}" do
      role = described_class.from_xml(%(<role type="#{type}"/>))
      expect(role.type).to eq type
      expect(described_class.to_xml(role))
        .to be_xml_equivalent_to(%(<role type="#{type}"/>))
    end
  end

  %w[reazer reader].each do |old_spelling|
    describe "a document that carries the old #{old_spelling} spelling" do
      it "loads as realizer and serialises realizer" do
        role = described_class.from_xml(%(<role type="#{old_spelling}"/>))
        expect(role.type).to eq "realizer"
        expect(described_class.to_xml(role)).to include('type="realizer"')
      end

      it "reads the alias from JSON, YAML and the constructor too" do
        json_role = described_class.from_json(%({"type":"#{old_spelling}"}))
        yaml_role = described_class.from_yaml("type: #{old_spelling}")
        built_role = described_class.new(type: old_spelling)
        expect([json_role, yaml_role, built_role].map(&:type))
          .to all(eq("realizer"))
      end
    end
  end

  it "rejects a value outside the vocabulary" do
    role = described_class.from_xml('<role type="bogus"/>')
    errors = role.validate.map(&:to_s)
    expect(errors).to include(/type is `bogus`/)
    expect(errors.first).to include(*vocabulary)
  end

  it "agrees with the role values of the RelaxNG grammar" do
    path = Relaxng.grammar_path "../../grammar/biblio.rng"
    grammar = Nokogiri::XML(File.read(path))
    values = grammar.xpath(
      '//xmlns:define[@name="ContributorRoleType"]//xmlns:value',
      xmlns: "http://relaxng.org/ns/structure/1.0",
    ).map(&:text)
    expect(values.sort).to eq role_values.sort
  end
end

describe Relaton::Bib::Contributor do
  it "round-trips the document functions of its roles" do
    input = <<~XML
      <contributor>
        <role type="proposer"/>
        <role type="secretariat"/>
        <role type="drafting-organization"/>
        <organization>
          <name>Example Body</name>
        </organization>
      </contributor>
    XML
    item = described_class.from_xml(input)
    expect(item.role.map(&:type))
      .to eq %w[proposer secretariat drafting-organization]
    expect(described_class.to_xml(item)).to be_xml_equivalent_to input
  end
end
