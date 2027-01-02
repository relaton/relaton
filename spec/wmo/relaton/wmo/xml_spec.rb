# frozen_string_literal: true

# Validates that the XML produced by a WMO item conforms to the WMO grammar
# in grammar/relaton-wmo-compile.rng. Guards the Ext fields mapping (a wrong
# element name would round-trip through YAML but fail here); relaton#1028.
RSpec.describe "Relaton::Wmo XML schema" do
  # CWD is spec/wmo/, so ../../grammar resolves to the repo-root grammar/ dir.
  let(:schema) { Relaxng.new "../../grammar/relaton-wmo-compile.rng" }

  def validate(item)
    schema.validate Relaton::Wmo::Bibdata.to_xml(item)
  end

  it "validates a WMO-No. record with typed Ext fields" do
    item = Relaton::Wmo::Item.from_yaml <<~YAML
      ---
      id: rec
      type: standard
      title:
      - language: en
        content: Guide to Instruments and Methods of Observation
        type: main
      docidentifier:
      - content: WMO-No. 8
        type: WMO
        primary: true
      docnumber: '8'
      ext:
        doctype: technical-regulations
        flavor: wmo
        urn: urn:mrn:wmo:pub:wmo-8
        webpage: https://library.wmo.int/8
    YAML
    expect(validate(item)).to eq []
  end

  it "validates a record with no optional Ext fields" do
    item = Relaton::Wmo::Item.from_yaml <<~YAML
      ---
      id: rec2
      type: standard
      title:
      - language: en
        content: Annual Report
        type: main
      docidentifier:
      - content: GAW Report No. 234
        type: WMO
        primary: true
      docnumber: '234'
      ext:
        doctype: report
        flavor: wmo
    YAML
    expect(validate(item)).to eq []
  end
end
