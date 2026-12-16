# frozen_string_literal: true

RSpec.describe Relaton::Bsh::Docidentifier do
  it "soft-parses a BSH id and keeps its pubid" do
    d = described_class.new(content: "BSH 20061", type: "BSH", primary: true)
    expect(d.pubid).to be_a(Pubid::Bsh::Identifier)
    expect(d.pubid.to_s).to eq("BSH 20061")
  end

  it "keeps a non-BSH string as plain content" do
    d = described_class.new(content: "978-3-96490-378-5", type: "ISBN")
    expect(d.pubid).to be_nil
    expect(d.content).to eq("978-3-96490-378-5")
  end

  it "keeps the inherited mutation hooks as no-ops" do
    d = described_class.new(content: "BSH 20061", type: "BSH")
    expect { d.remove_part! }.not_to raise_error
    expect { d.remove_date! }.not_to raise_error
    expect { d.to_all_parts! }.not_to raise_error
    expect(d.content).to eq("BSH 20061")
  end
end
