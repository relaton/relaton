describe Relaton::Ogc::Bibitem do
  let(:file) { "fixtures/bibitem.xml" }
  let(:input_xml) { File.read file, encoding: "UTF-8" }
  let(:item) { described_class.from_xml input_xml }

  it "round trip" do
    expect(described_class.to_xml(item)).to be_xml_equivalent_to input_xml
    schema = Relaxng.new "../../grammar/relaton-ogc-compile.rng"
    errors = schema.validate file
    expect(errors).to eq []
  end

  it "lists the public-rfc stage in the RelaxNG grammar" do
    grammar = Nokogiri::XML(File.read("../../grammar/relaton-ogc.rng"))
    stages = grammar.xpath(
      '//xmlns:define[@name="StageType"]//xmlns:value',
      xmlns: "http://relaxng.org/ns/structure/1.0",
    ).map(&:text)
    expect(stages).to include("public-rfc")
    expect(stages).not_to include("public-ref")
  end
end
