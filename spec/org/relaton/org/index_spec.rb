# frozen_string_literal: true

# The index over a directory of unit records (relaton/relaton#679): what it
# reads, what it resolves, and the maps it derives and caches.
RSpec.describe Relaton::Org::Index do
  subject(:index) { described_class.load(dir) }

  let(:register) { built_register }
  let(:dir) { @dir }

  before do
    @dir = Dir.mktmpdir("relaton-org-index")
    register.each do |name, yaml|
      File.write(File.join(@dir, "#{name}.yaml"), yaml)
    end
  end

  after { FileUtils.remove_entry(@dir) }

  describe ".load over the reference instances and the built set" do
    it "reads every file as a unit record" do
      expect(index.records.length).to eq(built_register.length)
      expect(index.records).to all(be_a(Relaton::Org::Unit))
    end

    it "keeps the directory it read" do
      expect(index.dir).to eq(dir)
    end

    it "answers no record for a directory that holds none" do
      Dir.mktmpdir("relaton-org-index") do |empty|
        expect(described_class.load(empty).records).to be_empty
      end
    end
  end

  describe ".load over a directory with a broken file" do
    let(:register) { built_records.merge("broken" => "not: [a, unit") }

    it "reports the file with its path instead of skipping it" do
      expect { index }.to raise_error(Relaton::Org::Error) do |error|
        expect(error.message).to include(File.join(dir, "broken.yaml"))
        expect(error.message).to include("does not read as a Relaton::Org::Unit")
      end
    end
  end

  describe ".load over a directory that holds a register URI twice" do
    let(:register) do
      built_records.merge("iso-tc-1-copy" => built_records.fetch("iso-tc-1"))
    end

    it "reports the record the register holds twice" do
      expect { index }.to raise_error(Relaton::Org::Error, /twice/)
    end
  end

  describe "identity resolution" do
    it "resolves the two records of the joint committee to one unit" do
      expect(index.records_of(jtc1_notation).map(&:id)).to contain_exactly(
        "https://relaton.org/units/iso/45020",
        "https://relaton.org/units/iec/3387",
      )
    end

    it "names the record whose register mints the identifier the other " \
       "refers to as the canonical one" do
      expect(index.find(jtc1_notation).id)
        .to eq("https://relaton.org/units/iso/45020")
    end

    it "answers the canonical record however the unit is named" do
      expect(index.find("https://relaton.org/units/iec/3387").id)
        .to eq("https://relaton.org/units/iso/45020")
      expect(index.find("iso/iec jtc 1").id)
        .to eq("https://relaton.org/units/iso/45020")
      expect(index.find("ISO/TC 1").id)
        .to eq("https://relaton.org/units/iso/tc/1")
    end

    it "keeps the records of a unit no other register holds as one record" do
      expect(index.records_of("ISO/TC 1/SC 2/WG 3").length).to eq(1)
    end

    it "counts the units the registers resolve" do
      expect(index.groups.length).to eq(built_register.length - 1)
      expect(index.cross_register_units).to eq(1)
    end

    it "raises when a notation names several units under several schemes" do
      expect { index.find("SHARED") }
        .to raise_error(Relaton::Org::Error, /SHARED names several units/)
    end

    it "answers nothing for an identifier no record states" do
      expect(index.find("ISO/TC 999")).to be_nil
      expect(index.records_of("ISO/TC 999")).to be_empty
    end
  end

  describe "the maps over the parentage" do
    let(:tc1) { "https://relaton.org/units/iso/tc/1" }
    let(:sc2) { "https://relaton.org/units/iso/tc/1/sc/2" }
    let(:wg3) { "https://relaton.org/units/iso/tc/1/sc/2/wg/3" }
    let(:jtc1) { "https://relaton.org/units/iso/45020" }

    it "states the parents of a unit through every record of it" do
      expect(index.parent_keys_of(sc2)).to eq([tc1])
    end

    it "states the children of a unit as the reverse edge" do
      expect(index.child_keys_of(tc1)).to eq([sc2])
    end

    it "states no parent for a unit whose parents are organizations" do
      expect(index.parent_keys_of(jtc1)).to be_empty
    end

    it "computes the ancestors and the descendants and caches them" do
      expect(index.ancestor_keys_of(wg3)).to contain_exactly(tc1, sc2)
      expect(index.descendant_keys_of(tc1)).to contain_exactly(sc2, wg3)
      expect(index.ancestor_keys_of(wg3))
        .to equal(index.ancestor_keys_of(wg3))
    end

    it "answers no ancestor for a root unit" do
      expect(index.ancestor_keys_of(tc1)).to be_empty
    end
  end

  describe "the paths over a set of parents" do
    let(:jtc8_paths) { index.paths_of(index.group_of(jtc8_notation).key) }

    it "gives the joint technical committee one path per parent" do
      expect(jtc8_paths.length).to eq(6)
      expect(jtc8_paths.map { |path| path[0].id })
        .to all(eq("https://relaton.org/units/cie/jtc/08"))
    end

    it "walks a path through the record a parentage resolves to, and " \
       "through that record's own parentage" do
      through_record = jtc8_paths.find do |path|
        path[1].is_a?(Relaton::Org::Unit)
      end
      expect(through_record.map do |node|
        node.is_a?(Relaton::Org::Unit) ? node.id : node.notation
      end).to eq(["https://relaton.org/units/cie/jtc/08",
                  "https://relaton.org/units/cie/division/1", "CIE"])
    end

    it "ends a path at the parentage as it is stated where nothing resolves " \
       "to it" do
      stated = jtc8_paths.filter_map do |path|
        path[1] unless path[1].is_a?(Relaton::Org::Unit)
      end
      expect(stated.map(&:ref)).to match_array(
        %w[
          https://relaton.org/units/cie/division/2
          https://relaton.org/units/cie/division/3
          https://relaton.org/units/cie/division/4
          https://relaton.org/units/cie/division/6
          https://relaton.org/units/cie/division/8
        ],
      )
    end

    it "gives a unit without unit parents one path of itself" do
      paths = index.paths_of(index.group_of("ISO/TC 1").key)
      expect(paths).to eq([[index.find("ISO/TC 1")]])
    end
  end

  describe "the edges of the events" do
    it "states the successor an event names as a group where the register " \
       "holds it" do
      successors = index.successor_nodes_of(
        index.group_of("CEN/TC 99/WG 1").key,
      )
      expect(successors.map { |node| node.canonical.id })
        .to eq(["https://relaton.org/units/cen/new"])
    end

    it "states the predecessor of the successor as the reverse edge" do
      predecessors = index.predecessor_nodes_of(
        index.group_of("CEN/TC 99").key,
      )
      expect(predecessors.map { |node| node.canonical.id })
        .to eq(["https://relaton.org/units/cen/old"])
    end

    it "keeps a unit an event names that resolves to nothing as the " \
       "reference the event states it by" do
      expect(index.successor_nodes_of(index.group_of("SG21").key)).to be_empty
      predecessors = index.predecessor_nodes_of(index.group_of("SG21").key)
      expect(predecessors.map { |node| [node.scheme, node.notation] })
        .to contain_exactly(%w[itu-t-sg SG9], %w[itu-t-sg SG16])
    end
  end

  # The identifier shapes the published register carries: OIML's canonical
  # path with the oiml-tc and oiml-sc lookup attributes derived from it, the
  # designation every body numbers for itself, and the designation ITU-R
  # reuses across periods. The examples are named for the behaviour the
  # critique of relaton/relaton#706 found wrong.
  describe "identity over the register's own identifier shapes" do
    let(:register) { register_cases }

    it "keeps an OIML technical committee, its subcommittee and its project " \
       "group apart: a derived lookup attribute is no identity" do
      expect(index.find("TC8").id).to eq("https://relaton.org/units/oiml/tc8")
      expect(index.find("TC8/SC1").id)
        .to eq("https://relaton.org/units/oiml/tc8-sc1")
      expect(index.find("TC10/p1").id)
        .to eq("https://relaton.org/units/oiml/tc10-p1")
      expect(index.records_of("TC8/SC1").map(&:id))
        .to eq(["https://relaton.org/units/oiml/tc8-sc1"])
    end

    it "states the OIML technical committee as the parent of its " \
       "subcommittee, never as its identity" do
      expect(index.parent_keys_of("https://relaton.org/units/oiml/tc8-sc1"))
        .to eq(["https://relaton.org/units/oiml/tc8"])
      expect(index.descendant_keys_of("https://relaton.org/units/oiml/tc8"))
        .to eq(["https://relaton.org/units/oiml/tc8-sc1"])
    end

    it "raises for the subcommittee designation every OIML technical " \
       "committee numbers, instead of answering one arbitrary subcommittee" do
      expect { index.find("SC1") }
        .to raise_error(Relaton::Org::Error) do |error|
          expect(error.message).to include("SC1 names several units")
          expect(error.message).to include("oiml/tc8-sc1")
          expect(error.message).to include("oiml/tc10-sc1")
          expect(error.message).to include("oiml-tc-path")
        end
    end

    it "raises for the designation TC 1, which ISO, IEC and CEN each state, " \
       "instead of silently answering the IEC unit" do
      expect { index.find("TC 1") }
        .to raise_error(Relaton::Org::Error) do |error|
          expect(error.message).to include("TC 1 names several units")
          expect(error.message).to include("iso/45432", "iso-reference")
          expect(error.message).to include("iec/1231", "iec-reference")
          expect(error.message).to include("cen/5985", "cen-reference")
        end
    end

    it "resolves a notation that is the whole canonical notation of one " \
       "unit, and a non-canonical one only with its scheme" do
      expect(index.find("ISO/TC 1").id)
        .to eq("https://relaton.org/units/iso/45432")
      expect(index.find("TC 1", scheme: "iec-reference").id)
        .to eq("https://relaton.org/units/iec/1231")
      expect(index.find("TC 1", scheme: "iso-reference")).to be_nil
    end

    it "does not make a locally scoped notation unique by qualifying it " \
       "with its scheme" do
      expect { index.find("SC1", scheme: "oiml-sc") }
        .to raise_error(Relaton::Org::Error, /SC1 names several units/)
      expect { index.find("TC10", scheme: "oiml-tc") }
        .to raise_error(Relaton::Org::Error, /TC10 names several units/)
    end

    it "keeps a designation reused across periods apart, and raises for it" do
      reused = index.groups.select do |group|
        group.records.any? { |record| record.id.include?("itu-r/wp-6b") }
      end
      expect(reused.length).to eq(2)
      expect { index.find("WP 6B") }
        .to raise_error(Relaton::Org::Error) do |error|
          expect(error.message).to include("WP 6B names several units")
          expect(error.message).to include("itu-r/wp-6b-2019")
          expect(error.message).to include("itu-r/wp-6b-2023")
        end
    end

    it "joins the ISO and IEC records of the joint committee through the " \
       "ISO reference, canonical on the ISO side" do
      expect(index.records_of("ISO/IEC JTC 1").map(&:id)).to contain_exactly(
        "https://relaton.org/units/iso/45020",
        "https://relaton.org/units/iec/3387",
      )
      expect(index.find("ISO/IEC JTC 1").id)
        .to eq("https://relaton.org/units/iso/45020")
      expect(index.groups.length).to eq(register.length - 1)
    end
  end
end
