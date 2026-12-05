describe Relaton::Ietf::Ext do
  # A `values:` list is not enforced when an area is assigned or parsed: an
  # area outside the list is kept, and reported by #validate and #validate!.
  shared_examples "a declared area" do |area|
    it area do
      ext = described_class.from_xml <<~XML
        <ext schema-version="v1.1.2"><doctype>rfc</doctype><area>#{area}</area></ext>
      XML
      expect(ext.area).to eq [area]
      expect(ext.validate).to be_empty
    end
  end

  # Active areas of the datatracker that the former list did not carry.
  it_should_behave_like "a declared area", "art"
  it_should_behave_like "a declared area", "wit"

  it "reports an area outside the declared values" do
    ext = described_class.from_xml <<~XML
      <ext schema-version="v1.1.2"><doctype>rfc</doctype><area>no-such-area</area></ext>
    XML
    expect(ext.area).to eq ["no-such-area"]
    expect(ext.validate.map(&:class)).to eq [Lutaml::Model::InvalidValueError]
    expect { ext.validate! }.to raise_error Lutaml::Model::ValidationError
  end
end
