require "yaml"

RESEARCH_BODIES = %w[
  3gpp bipm bsi calconnect cen cie csa dsa elf enosema evs gb iala iec ieee
  ietf iho iso itu jcgm jis m3aawg mbxif nist ogc oiml pdfa plateau ribose swf
  un wmo
].freeze

describe Relaton::Org::Schemes do
  let(:schemes) { described_class }

  def scheme_file(scheme)
    path = File.join(Relaton::Org::Schemes::DIR, "#{scheme}.yaml")
    YAML.safe_load(File.read(path, encoding: "UTF-8"))
  end

  describe "schemes" do
    it "reads the seven vocabularies from the data directory" do
      expect(schemes.schemes).to contain_exactly(
        :event_types, :functions, :identifier_schemes, :kinds,
        :liaison_types, :member_roles, :status
      )
    end

    it "versions every scheme" do
      versions = schemes.schemes.map { |scheme| schemes.version(scheme) }
      expect(versions).to all(be_a(Integer))
    end
  end

  describe "kinds" do
    it "groups the shared concepts in their families" do
      expect(schemes.concepts.size).to eq(52)
      expect(schemes.descendants("coordination")).to eq(
        %w[coordination-committee coordination-group joint-committee
           standards-coordinating-committee],
      )
      expect(schemes.family_of("reportership")).to eq("technical-bodies")
      expect(schemes.concepts).to all(satisfy { |c| schemes.family_of(c) })
    end

    it "gives each concept the duration of its concept or its family" do
      expect(schemes.families["governance"]).to eq("standing")
      expect(schemes.families["technical-bodies"]).to eq(
        %w[standing period-bound time-bound],
      )
      expect(schemes.duration_of("general-assembly")).to eq("standing")
      expect(schemes.duration_of("technical-committee")).to eq("standing")
      expect(schemes.duration_of("study-group")).to eq("period-bound")
      expect(schemes.duration_of("working-group")).to eq("time-bound")
      expect(schemes.duration_of("technical-area")).to be_nil
      expect(schemes.duration_of("colour")).to be_nil
    end

    it "maps the term of CIE JTC 08 to the joint technical committee" do
      concept = schemes.resolve(:kinds, "cie", "Joint Technical Committee")
      expect(concept).to eq("joint-technical-committee")
      expect(schemes.family_of(concept)).to eq("technical-bodies")
    end

    it "maps a term by an abbreviation beside it, whatever the case" do
      expect(schemes.resolve(:kinds, "ietf", "wg")).to eq("working-group")
      expect(schemes.resolve(:kinds, "iec", "SyC")).to eq("systems-committee")
      expect(schemes.resolve(:kinds, "cie", "tmb"))
        .to eq("technical-management-board")
    end

    it "holds every body of the research files" do
      expect(schemes.bodies(:kinds)).to contain_exactly(*RESEARCH_BODIES)
    end

    it "maps every local term of every body to a concept that exists" do
      data = scheme_file(:kinds)
      mappings = data["bodies"].flat_map do |body, entries|
        entries.map do |entry|
          [body, entry["shared"], entry["term"],
           *entry.fetch("abbreviations", [])]
        end
      end
      expect(mappings.size).to eq(164)
      mappings.each do |body, shared, *terms|
        expect(data["concepts"]).to have_key(shared), "#{body}: #{shared}"
        terms.each do |term|
          expect(schemes.resolve(:kinds, body, term)).to eq(shared)
        end
      end
      expect(mappings.map { |_, shared, *_| shared }.uniq.size).to eq(50)
    end
  end

  describe "status" do
    it "holds the eight shared values" do
      expect(schemes.shared(:status)).to eq(
        %w[proposed active suspended dormant concluded abandoned replaced
           unknown],
      )
    end

    it "maps each body's own value as the scheme lists it" do
      expect(schemes.resolve(:status, "ietf", "BOF Concluded"))
        .to eq("abandoned")
      expect(schemes.resolve(:status, "ietf", "Replaced")).to eq("replaced")
      expect(schemes.resolve(:status, "ogc", "inactive")).to eq("dormant")
      expect(schemes.resolve(:status, "ogc", "persistent")).to eq("active")
      expect(schemes.resolve(:status, "iso", "Suspended")).to eq("suspended")
      expect(schemes.resolve(:status, "gb", "成立 (established)")).to eq("active")
      expect(schemes.resolve(:status, "iec", "Obsolete")).to eq("replaced")
      expect(schemes.resolve(:status, "ieee", "Hibernating")).to eq("suspended")
    end

    it "maps every value of every body to a shared status that exists" do
      data = scheme_file(:status)
      data["bodies"].each do |body, entries|
        entries.each do |entry|
          expect(data["values"]).to include(entry["shared"]),
                                    "#{body}: #{entry}"
          expect(schemes.resolve(:status, body,
                                 entry["term"])).to eq(entry["shared"])
        end
      end
    end
  end

  describe "functions, member roles, event types and liaison types" do
    it "carries the contributor roles beside the document functions" do
      functions = schemes.shared(:functions)
      expect(functions).to include(
        "author", "prime", "other", "former", "secretariat", "proposer",
        "authority", "issuer", "drafting-organization", "mirror-of",
        "rapporteur", "editor", "publisher", "authorizer"
      )
      expect(schemes.definition(:functions, "author"))
        .to eq("the body that adopted the document")
      expect(schemes.resolve(:functions, "3gpp", "WG prime")).to eq("prime")
      expect(schemes.resolve(:functions, "jis", "原案作成団体"))
        .to eq("drafting-organization")
      expect(schemes.resolve(:functions, "bsi", "mirror committee"))
        .to eq("mirror-of")
    end

    it "maps the member roles the bodies name" do
      expect(schemes.shared(:member_roles)).to include(
        "p-member", "o-member", "observer", "delegate", "national-body"
      )
      expect(schemes.resolve(:member_roles, "iso",
                             "pMembers")).to eq("p-member")
      expect(schemes.resolve(:member_roles, "ietf", "liaiman"))
        .to eq("liaison-manager")
    end

    it "maps the event types the bodies name" do
      expect(schemes.shared(:event_types)).to eq(
        %w[formation charter activation suspension dormancy resumption renaming
           reparenting merger split transfer-of-work conclusion abandonment
           replacement],
      )
      expect(schemes.resolve(:event_types, "iec", "transfer of documents"))
        .to eq("transfer-of-work")
      expect(schemes.resolve(:event_types, "ieee",
                             "change of Standards Committee"))
        .to eq("reparenting")
      expect(schemes.resolve(:event_types, "bipm",
                             "renaming")).to eq("renaming")
    end

    it "maps the liaison types the bodies name" do
      expect(schemes.shared(:liaison_types)).to eq(
        %w[iso-a iso-b iso-c iso-d ietf-liaison organizational-liaison],
      )
      expect(schemes.resolve(:liaison_types, "iec",
                             "category A")).to eq("iso-a")
      expect(schemes.resolve(:liaison_types, "calconnect",
                             "Category A Liaison"))
        .to eq("iso-a")
    end

    it "maps every term of every body to a shared value that exists" do
      %i[functions member_roles event_types liaison_types].each do |scheme|
        data = scheme_file(scheme)
        data["bodies"].each do |body, entries|
          entries.each do |entry|
            expect(schemes.shared(scheme)).to include(entry["shared"]),
                                              "#{scheme} #{body}: #{entry}"
            expect(schemes.resolve(scheme, body, entry["term"]))
              .to eq(entry["shared"])
          end
        end
      end
    end
  end

  describe "identifier schemes" do
    it "names the positional forms and the real notations of a body" do
      oiml = schemes.identifier_schemes("oiml").first
      expect(oiml["scheme"]).to eq("oiml-tc-path")
      expect(oiml["positional"]).to be(true)
      expect(oiml["forms"]).to include("TCn/SCn/pn")
      expect(oiml["notations"]).to include("TC8/SC1/p12")

      itu = schemes.identifier_schemes("itu")
      expect(itu.map { |entry| entry["scheme"] })
        .to include("itu-t-wp", "itu-t-q", "itu-r-jtg")
      expect(itu.find { |entry| entry["scheme"] == "itu-r-jtg" }["notations"])
        .to eq(["JTG 1-6-8-9"])
    end

    it "holds an identifier scheme for every body of the research files" do
      bodies = schemes.bodies(:identifier_schemes)
      expect(bodies).to match_array(RESEARCH_BODIES)
      bodies.each do |body|
        entries = schemes.identifier_schemes(body)
        expect(entries).not_to be_empty, body
        entries.each do |entry|
          expect(entry["scheme"]).to match(/\A[A-Za-z0-9][A-Za-z0-9-]*\z/)
          expect(entry["notations"]).not_to be_empty, "#{body}: #{entry}"
        end
      end
    end
  end

  describe "a term no scheme knows" do
    it "answers a positioned diagnostic" do
      diagnostic = schemes.resolve(:kinds, "itu", "Rapporteur Team",
                                   at: "itu-t/sg-21")
      expect(diagnostic).to be_a(Relaton::Org::Schemes::Diagnostic)
      expect(diagnostic.scheme).to eq(:kinds)
      expect(diagnostic.body).to eq("itu")
      expect(diagnostic.term).to eq("Rapporteur Team")
      expect(diagnostic.at).to eq("itu-t/sg-21")
      expect(diagnostic.version).to eq(1)
      expect(diagnostic.source).to eq("relaton/org/schemes/kinds.yaml")
      expect(diagnostic.to_s).to eq(
        "kinds v1 (relaton/org/schemes/kinds.yaml): itu has no shared value " \
        'for "Rapporteur Team" at itu-t/sg-21',
      )
      expect(schemes.known?(:kinds, "itu", "Rapporteur Team")).to be(false)
      expect(schemes.known?(:kinds, "itu", "Rapporteur group")).to be(true)
    end

    it "answers a diagnostic for a body the scheme does not hold" do
      diagnostic = schemes.resolve(:status, "acme", "Active")
      expect(diagnostic).to be_a(Relaton::Org::Schemes::Diagnostic)
      expect(diagnostic.at).to be_nil
      expect(diagnostic.to_s).to eq(
        "status v1 (relaton/org/schemes/status.yaml): acme has no shared " \
        'value for "Active"',
      )
    end

    it "raises for a scheme that does not exist" do
      expect { schemes.version(:colours) }.to raise_error(KeyError)
    end
  end
end
