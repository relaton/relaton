describe Relaton::Bipm::StructuredIdentifier do
  let(:sid) do
    described_class.new(
      docnumber: "1000",
      part: "5",
      subpart: "6",
      appendix: "3",
      annexid: "4",
    )
  end

  it "exposes the four components (relaton#971)" do
    expect(sid.docnumber).to eq "1000"
    expect(sid.part).to eq "5"
    expect(sid.subpart).to eq "6"
    expect(sid.appendix).to eq "3"
    expect(sid.annexid).to eq "4"
  end

  it "serialises annexid and subpart to XML" do
    xml = Relaton::Bipm::Ext.to_xml(Relaton::Bipm::Ext.new(structuredidentifier: sid))
    expect(xml).to include "<annexid>4</annexid>"
    expect(xml).to include "<subpart>6</subpart>"
  end

  it "round-trips the four components through XML" do
    ext = Relaton::Bipm::Ext.new(structuredidentifier: sid)
    parsed = Relaton::Bipm::Ext.from_xml(Relaton::Bipm::Ext.to_xml(ext))
    s = parsed.structuredidentifier
    expect([s.docnumber, s.part, s.subpart, s.appendix, s.annexid])
      .to eq %w[1000 5 6 3 4]
  end

  it "round-trips the four components through YAML" do
    ext = Relaton::Bipm::Ext.new(structuredidentifier: sid)
    parsed = Relaton::Bipm::Ext.from_yaml(Relaton::Bipm::Ext.to_yaml(ext))
    s = parsed.structuredidentifier
    expect([s.docnumber, s.part, s.subpart, s.appendix, s.annexid])
      .to eq %w[1000 5 6 3 4]
  end

  it "clears part and subpart together in remove_part!" do
    sid.remove_part!
    expect(sid.part).to be_nil
    expect(sid.subpart).to be_nil
    expect(sid.appendix).to eq "3"
    expect(sid.annexid).to eq "4"
  end
end
