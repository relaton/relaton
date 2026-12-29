# frozen_string_literal: true

describe Relaton::Gb::CCS do
  def shareable?(value)
    defined?(Ractor) ? Ractor.shareable?(value) : value.frozen?
  end

  around do |example|
    Relaton::Diagnostics.sink = Relaton::Diagnostics::NullSink
    example.run
  ensure
    Relaton::Diagnostics.reset!
  end

  it "records a RELATON_GB_ISOICS diagnostic instead of printing the isoics warning" do
    diagnostics = Relaton::Diagnostics.collect do
      described_class.new(code: "L80")
    end

    expect(diagnostics.size).to eq 1
    diagnostic = diagnostics.first
    expect(diagnostic).to be_a Precono::Diagnostic
    expect(diagnostic.code).to eq "RELATON_GB_ISOICS"
    expect(diagnostic.severity).to eq "warning"
    expect(diagnostic.source).to eq "relaton"
    expect(diagnostic.message).to eq 'code "L80" not found in ICS list'
    expect(diagnostic.metadata).to eq("relaton.flavor" => "gb")
    expect(diagnostic).to be_frozen
    expect(shareable?(diagnostic)).to be true
  end

  it "does not print the isoics warning to stderr by itself" do
    Relaton::Diagnostics.sink = Relaton::Diagnostics::NullSink
    expect { described_class.new(code: "L80") }.not_to output.to_stderr
  end

  it "still resolves the CCS text from Cnccs" do
    expect(described_class.new(code: "L80").text).to eq "数据加密"
  end

  it "emits the Cnccs text when serialized from a new CCS" do
    expect(described_class.new(code: "L80").to_yaml).to include("text: 数据加密")
  end

  it "fills the Isoics description for a code listed there, matching from_yaml" do
    ccs = described_class.new(code: "13.280")
    expect(ccs.text).to eq "Radiation protection"

    yaml = ccs.to_yaml
    expect(described_class.from_yaml(yaml).to_yaml).to eq yaml
  end

  it "records a single diagnostic for a code parsed from XML" do
    diagnostics = Relaton::Diagnostics.collect do
      described_class.from_xml("<ccs><code>L80</code></ccs>")
    end

    expect(diagnostics.map(&:code)).to eq ["RELATON_GB_ISOICS"]
  end
end
