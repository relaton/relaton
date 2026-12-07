# frozen_string_literal: true

# The query surface over an index (relaton/relaton#679): every answer states
# records and counts, and every status answer states whether the assignment
# in force is stated or inferred.
RSpec.describe Relaton::Org::Query do
  subject(:query) { described_class.new(index) }

  let(:index) { Relaton::Org::Index.load(dir) }
  let(:register) { built_register }
  let(:dir) { @dir }

  before do
    @dir = Dir.mktmpdir("relaton-org-query")
    register.each do |name, yaml|
      File.write(File.join(@dir, "#{name}.yaml"), yaml)
    end
  end

  after { FileUtils.remove_entry(@dir) }

  describe "list and search" do
    it "answers the records that match and the counts over them" do
      result = query.search(sdo: "ISO")

      expect(result).to be_a(Relaton::Org::Query::Result)
      expect(result.total).to eq(4)
      expect(result.records.map(&:id)).to include(
        "https://relaton.org/units/iso/tc/1",
        "https://relaton.org/units/iso/45020",
      )
    end

    it "answers the same records from list as from search" do
      expect(query.list(sdo: "ISO").records)
        .to eq(query.search(sdo: "ISO").records)
    end

    it "counts by sdo, kind, status and secretariat" do
      facets = query.list.facets

      expect(facets.keys).to contain_exactly("sdo", "kind", "status",
                                             "secretariat")
      expect(facets["sdo"]).to include("ISO" => 4, "IEC" => 1, "CEN" => 2)
      expect(facets["status"]).to include("active" => 12, "concluded" => 1,
                                          "none" => 2)
      expect(facets["secretariat"]).to include("BSI" => 1, "ANSI" => 1,
                                               "none" => 13)
    end

    it "raises for a filter the surface does not read" do
      expect { query.search(unit: "ISO/TC 1") }
        .to raise_error(Relaton::Org::Error, /no filter unit/)
    end

    it "answers the free text over names, abbreviations and notations" do
      expect(query.search(q: "screw").records.map(&:id))
        .to eq(["https://relaton.org/units/iso/tc/1"])
      expect(query.search(q: "3387").records.map(&:id))
        .to eq(["https://relaton.org/units/iec/3387"])
      expect(query.search(q: "Screw threads").total).to eq(1)
    end
  end

  describe "the filters of the surface" do
    it "filters by kind and by the family the kind belongs to" do
      expect(query.search(kind: "working-group").records.map(&:id))
        .to contain_exactly("https://relaton.org/units/iso/tc/1/sc/2/wg/3",
                            "https://relaton.org/units/cen/old")
      expect(query.search(kind: "technical-bodies").records.map(&:id))
        .to contain_exactly(
          "https://relaton.org/units/iso/tc/1",
          "https://relaton.org/units/iso/tc/1/sc/2",
          "https://relaton.org/units/iso/tc/1/sc/2/wg/3",
          "https://relaton.org/units/iso/45020",
          "https://relaton.org/units/iec/3387",
          "https://relaton.org/units/bipm/renamed",
          "https://relaton.org/units/bipm/cctf",
          "https://relaton.org/units/cen/old",
          "https://relaton.org/units/cen/new",
          "https://relaton.org/units/itu-t/sg/21",
          "https://relaton.org/units/cie/jtc/08",
          "https://relaton.org/units/cie/division/1",
          "https://relaton.org/units/ogc/inferred",
        )
    end

    it "filters by the body the sdo names" do
      expect(query.search(sdo: "CEN").total).to eq(2)
      expect(query.search(sdo: "Open Geospatial Consortium").total).to eq(1)
    end

    it "filters by member and by secretariat" do
      expect(query.search(member: "LNE").records.map(&:id))
        .to eq(["https://relaton.org/units/bipm/renamed"])
      expect(query.search(secretariat: "ANSI").records.map(&:id))
        .to eq(["https://relaton.org/units/iso/45020"])
    end

    it "filters by the duration of the kind" do
      expect(query.search(sdo: "ISO", duration: "standing").records.map(&:id))
        .to contain_exactly("https://relaton.org/units/iso/tc/1",
                            "https://relaton.org/units/iso/tc/1/sc/2",
                            "https://relaton.org/units/iso/45020")
    end

    it "filters by the period an assignment states" do
      expect(query.search(period: "2023-2027").records.map(&:id))
        .to eq(["https://relaton.org/units/bipm/renamed"])
    end

    it "filters by parent, with and without the descendants of the parent" do
      without = query.search(parent: "ISO/TC 1")
      with = query.search(parent: "ISO/TC 1", with_descendants: true)

      expect(without.records.map(&:id))
        .to eq(["https://relaton.org/units/iso/tc/1/sc/2"])
      expect(with.records.map(&:id)).to contain_exactly(
        "https://relaton.org/units/iso/tc/1/sc/2",
        "https://relaton.org/units/iso/tc/1/sc/2/wg/3",
      )
    end

    it "states no unit parent for the joint committee whose parents are " \
       "organizations" do
      expect(query.search(parent: jtc1_notation).total).to eq(0)
    end

    it "filters by the register a record is held in, which separates the two " \
       "ITU sectors that sdo=ITU cannot" do
      records = register_cases.merge("itu-sg-21" =>
        built_register.fetch("itu-sg-21.yaml"))
      in_register_dir(records) do |dir|
        sectors = described_class.new(Relaton::Org::Index.load(dir))
        expect(sectors.search(sdo: "ITU").records.map(&:id))
          .to contain_exactly("https://relaton.org/units/itu-t/sg/21",
                              "https://relaton.org/units/itu-r/wp-6b-2019",
                              "https://relaton.org/units/itu-r/wp-6b-2023")
        expect(sectors.search(register: "itu-t").records.map(&:id))
          .to eq(["https://relaton.org/units/itu-t/sg/21"])
        expect(sectors.search(register: "itu-r").records.map(&:id))
          .to contain_exactly("https://relaton.org/units/itu-r/wp-6b-2019",
                              "https://relaton.org/units/itu-r/wp-6b-2023")
      end
    end

    it "answers a query for a broader kind with every concept narrower than " \
       "it" do
      expect(query.search(kind: "committee").records.map(&:id))
        .to include("https://relaton.org/units/iso/tc/1")
    end
  end

  describe "the status of an answer" do
    it "filters by the shared status of the assignment in force" do
      expect(query.search(status: "active").total).to eq(12)
      expect(query.search(status: "concluded").records.map(&:id))
        .to eq(["https://relaton.org/units/cen/old"])
    end

    it "filters by the assignment in force at a date" do
      expect(query.search(status_at: "1985-01-01").total).to eq(11)
      expect(query.search(status_at: "2020-01-01").total).to eq(12)
      expect(query.search(status_at: "1985-01-01", sdo: "ITU").total)
        .to eq(0)
      expect(query.search(status_at: "2025-01-01", sdo: "ITU").total).to eq(1)

      renamed_before = query.search(status_at: "1985-01-01", sdo: "BIPM")
      renamed_after = query.search(status_at: "2020-01-01", sdo: "BIPM")

      expect(renamed_before.assignments
        .fetch("https://relaton.org/units/bipm/renamed").status)
        .to eq("dormant")
      expect(renamed_after.assignments
        .fetch("https://relaton.org/units/bipm/renamed").status)
        .to eq("active")
    end

    it "distinguishes an inferred assignment from a stated one in every " \
       "answer" do
      active = query.search(status: "active")

      expect(active.assignments
        .fetch("https://relaton.org/units/ogc/inferred").certainty)
        .to eq("inferred")
      expect(active.assignments.values.count do |assignment|
        assignment.certainty == "stated"
      end).to eq(8)
      expect(query.search(status: "active", certainty: "inferred")
        .records.map(&:id)).to contain_exactly(
          "https://relaton.org/units/ogc/inferred",
          "https://relaton.org/units/cie/jtc/08",
          "https://relaton.org/units/cie/division/1",
          "https://relaton.org/units/bipm/cctf",
        )
      expect(query.search(status: "active", certainty: "stated").total)
        .to eq(8)
    end

    it "raises for a date the records' own pattern cannot read" do
      expect { query.search(status_at: "June 1985") }
        .to raise_error(Relaton::Org::Error, /June 1985/)
    end
  end

  describe "find and records_of" do
    it "answers the canonical record and every record of the unit" do
      expect(query.find(jtc1_notation).id)
        .to eq("https://relaton.org/units/iso/45020")
      expect(query.records_of(jtc1_notation).map(&:id)).to contain_exactly(
        "https://relaton.org/units/iso/45020",
        "https://relaton.org/units/iec/3387",
      )
    end

    it "carries no documents method: the reverse edge from a bibliographic " \
       "item is part 6 (relaton/relaton#680)" do
      expect(query).not_to respond_to(:documents_of)
    end
  end

  describe "the navigation" do
    it "answers the children and the descendants of a unit as records" do
      expect(query.children("ISO/TC 1").map(&:id))
        .to eq(["https://relaton.org/units/iso/tc/1/sc/2"])
      expect(query.descendants("ISO/TC 1").map(&:id)).to contain_exactly(
        "https://relaton.org/units/iso/tc/1/sc/2",
        "https://relaton.org/units/iso/tc/1/sc/2/wg/3",
      )
    end

    it "answers the ancestors of a unit from its paths" do
      expect(query.ancestors("ISO/TC 1/SC 2/WG 3").map(&:id))
        .to contain_exactly("https://relaton.org/units/iso/tc/1",
                            "https://relaton.org/units/iso/tc/1/sc/2")
    end

    it "gives the joint technical committee of six divisions six paths" do
      paths = query.paths(jtc8_notation)

      expect(paths.length).to eq(6)
      expect(paths.map { |path| path[0].id })
        .to all(eq("https://relaton.org/units/cie/jtc/08"))
    end

    it "answers the successors from the events, and the predecessors of " \
       "the successor from the reverse edge" do
      successors = query.successors("CEN/TC 99/WG 1")

      expect(successors.map(&:id)).to eq(["https://relaton.org/units/cen/new"])
      expect(query.predecessors("CEN/TC 99").map(&:id))
        .to eq(["https://relaton.org/units/cen/old"])
    end

    it "keeps a unit nothing states as the reference the event states it by" do
      expect(query.predecessors("SG21").map do |node|
        [node.scheme, node.notation]
      end).to contain_exactly(%w[itu-t-sg SG9], %w[itu-t-sg SG16])
    end

    it "answers the events of a unit in the order of their dates, the " \
       "undated ones last" do
      events = query.events("UNIT-NEW")

      expect(events.map(&:type)).to eq(%w[formation renaming charter])
      expect(events.map(&:date)).to eq(["1956", "1997", nil])
    end
  end

  describe "at a date" do
    it "answers the unit as the date finds it, before and after the change" do
      before_change = query.at("UNIT-OLD", "1985-01-01")
      after_change = query.at("UNIT-OLD", "2020-01-01")

      expect(before_change).to be_a(Relaton::Org::Query::State)
      expect(before_change.identifiers.map(&:notation))
        .to eq(["UNIT-OLD"])
      expect(before_change.names.map(&:text))
        .to eq(["Unit before the renaming"])
      expect(before_change.status.status).to eq("dormant")
      expect(after_change.identifiers.map(&:notation))
        .to eq(["UNIT-NEW"])
      expect(after_change.names.map(&:text))
        .to eq(["Unit after the renaming"])
      expect(after_change.status.status).to eq("active")
    end

    it "says whether the assignment in force is stated or inferred" do
      expect(query.at("UNIT-OLD", "1985-01-01").status.certainty)
        .to eq("inferred")
      expect(query.at("UNIT-OLD", "2020-01-01").status.certainty)
        .to eq("stated")
    end

    it "answers the members and posts whose validity covers the date" do
      state = query.at("UNIT-OLD", "2005-06-01")
      late = query.at("UNIT-OLD", "2020-01-01")

      expect(state.membership.map { |m| m.member.abbreviation }).to eq(["LNE"])
      expect(state.posts.map(&:role)).to eq(["chair"])
      expect(late.membership).to be_empty
      expect(late.posts).to be_empty
    end

    it "answers nothing for a date the records' own pattern cannot read" do
      expect { query.at("UNIT-OLD", "1985") }.not_to raise_error
      expect { query.at("UNIT-OLD", "in 1985") }
        .to raise_error(Relaton::Org::Error, /in 1985/)
    end
  end

  # The identifier shapes the published register carries, named for the
  # behaviour the critique of relaton/relaton#706 found wrong: a designation
  # reused across periods is two units, resolved by a date, and a designation
  # several bodies state is resolved only by its scheme.
  describe "a designation reused across periods" do
    let(:register) { register_cases }

    it "names both units for the bare designation" do
      expect { query.find("WP 6B") }
        .to raise_error(Relaton::Org::Error) do |error|
          expect(error.message).to include("wp-6b-2019")
          expect(error.message).to include("wp-6b-2023")
        end
    end

    it "answers the unit whose stated validity covers the date" do
      earlier = query.at("WP 6B", "2020-01-01")
      later = query.at("WP 6B", "2024-01-01")

      expect(earlier.record.id)
        .to eq("https://relaton.org/units/itu-r/wp-6b-2019")
      expect(earlier.status.status).to eq("concluded")
      expect(later.record.id)
        .to eq("https://relaton.org/units/itu-r/wp-6b-2023")
      expect(later.status.status).to eq("active")
    end
  end

  describe "lookup by scheme" do
    let(:register) { register_cases }

    it "resolves a designation two bodies state only with the scheme" do
      expect { query.find("TC 1") }
        .to raise_error(Relaton::Org::Error, /TC 1 names several units/)
      expect(query.find("TC 1", scheme: "iec-reference").id)
        .to eq("https://relaton.org/units/iec/1231")
      expect(query.find("TC 1", scheme: "iso-reference")).to be_nil
    end

    it "resolves a non-canonical attribute with the scheme it is stated in" do
      expect(query.find("1231", scheme: "iec-org-id").id)
        .to eq("https://relaton.org/units/iec/1231")
    end

    it "does not make a locally scoped notation unique" do
      expect { query.find("SC1", scheme: "oiml-sc") }
        .to raise_error(Relaton::Org::Error, /SC1 names several units/)
    end
  end
end
