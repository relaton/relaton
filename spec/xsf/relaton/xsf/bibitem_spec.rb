describe Relaton::Xsf::Bibitem do
  let(:file) { "fixtures/bibitem.xml" }
  let(:input_xml) { File.read file, encoding: "UTF-8" }
  let(:item) { described_class.from_xml input_xml }

  it "round trip" do
    expect(described_class.to_xml(item)).to be_xml_equivalent_to input_xml
    expect(Relaxng.new("../../grammar/biblio-compile.rng").validate(input_xml))
      .to eq []
  end
end
