# The umbrella spec_helper requires "relaton/db"; Relaton.prefix_flavor is the
# top-level entry point defined in "relaton" (what real users require).
require "relaton"

RSpec.describe "Relaton.prefix_flavor" do
  it "resolves a single-owner prefix to one flavor, as an Array" do
    expect(Relaton.prefix_flavor("NIST")).to eq [Relaton::Nist]
  end

  it "resolves the IALA prefix" do
    expect(Relaton.prefix_flavor("IALA")).to eq [Relaton::Iala]
  end

  it "resolves the SAE prefix" do
    expect(Relaton.prefix_flavor("SAE")).to eq [Relaton::Sae]
  end

  it "resolves the BSH prefix" do
    expect(Relaton.prefix_flavor("BSH")).to eq [Relaton::Bsh]
  end

  it "resolves the NISO prefix" do
    expect(Relaton.prefix_flavor("NISO")).to eq [Relaton::Niso]
  end

  it "resolves a secondary prefix owned by the same flavor" do
    expect(Relaton.prefix_flavor("NBS")).to eq [Relaton::Nist]
  end

  it "resolves a conflicting prefix to all owning flavors, in registration order" do
    # SUPPORTED_GEMS lists relaton/iec before relaton/iso, so iec comes first.
    expect(Relaton.prefix_flavor("ISO/IEC")).to eq [Relaton::Iec, Relaton::Iso]
  end

  it "resolves a three-way joint prefix to every co-publisher" do
    expect(Relaton.prefix_flavor("ISO/IEC/IEEE"))
      .to eq [Relaton::Iec, Relaton::Iso, Relaton::Ieee]
  end

  # These prefixes are non-obvious and come straight from pubid's grammar,
  # proving the register is sourced from Pubid::<Flavor>.prefixes rather than
  # hand-coded lists (the relaton-db#103 review point).
  it "resolves a pubid-sourced non-obvious BSI prefix (DD)" do
    expect(Relaton.prefix_flavor("DD")).to eq [Relaton::Bsi]
  end

  it "resolves a pubid-sourced IEC series prefix (CISPR)" do
    expect(Relaton.prefix_flavor("CISPR")).to eq [Relaton::Iec]
  end

  # CEN's canonical @prefix is "CEN"; CLC is CENELEC's own token and reaches
  # the register only through Pubid::CenCenelec.prefixes.
  it "resolves a pubid-sourced CENELEC prefix (CLC)" do
    expect(Relaton.prefix_flavor("CLC")).to eq [Relaton::Cen]
  end

  # GB's canonical @prefix is "CN", which is not an identifier token, so it
  # stays out of the register once the list comes from Pubid::Gb.prefixes.
  it "resolves a pubid-sourced GB prefix (GB/T)" do
    expect(Relaton.prefix_flavor("GB/T")).to eq [Relaton::Gb]
  end

  it "does not register GB's canonical CN prefix" do
    expect(Relaton.prefix_flavor("CN")).to eq []
  end

  # HB is the Chinese aviation sector code in Pubid::Gb, a NIST handbook series
  # and a BSI handbook. SUPPORTED_GEMS lists relaton/gb first.
  it "resolves HB to every owning flavor" do
    expect(Relaton.prefix_flavor("HB")).to eq [Relaton::Gb, Relaton::Nist, Relaton::Bsi]
  end

  it "is case-insensitive" do
    expect(Relaton.prefix_flavor("iso/iec")).to eq Relaton.prefix_flavor("ISO/IEC")
  end

  it "tolerates surrounding whitespace" do
    expect(Relaton.prefix_flavor("  ISO/IEC  ")).to eq Relaton.prefix_flavor("ISO/IEC")
  end

  it "returns [] for an unknown prefix" do
    expect(Relaton.prefix_flavor("BOGUS")).to eq []
  end
end
