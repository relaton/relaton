require "yaml"

RESEARCH_BODIES = %w[
  3gpp bipm bsi calconnect cen cie csa dsa elf enosema evs gb iala iec ieee
  ietf iho iso itu jcgm jis m3aawg mbxif nist ogc oiml pdfa plateau ribose swf
  un wmo
].freeze

# Section 2 rows that fit no class of the addendum to the rulings
# (relaton/relaton#661), in the words of their file, kept out of the data until
# they are ruled. The Joint Task Group half of the ITU task group row is in the
# same case; the row itself is accounted for by its Task Group half.
# rubocop:disable-next Layout/LineLength
PENDING_ROWS = {
  "calconnect" => [
    "Provisional Committee (PC-XXX)",
  ],
  "cen" => [
    "Project Leader, Ad Hoc Group, Chairpersons' Advisory Group (CAG), Task Force, Editing Committee",
  ],
  "csa" => [
    "Strategic Steering Committee (SSC), e.g. \"Strategic Steering Committee on Transit and Passenger Rail\", \"Strategic Steering Committee on Requirements for Electrical Safety\"",
  ],
  "ietf" => [
    "Area Group (ag)",
    "Directorate (with reviews) (review)",
    "Administrative Group (adm)",
  ],
  "jis" => [
    "日本産業標準調査会 (Japanese Industrial Standards Committee, JISC), \"調査会\"",
  ],
  "ogc" => [
    "Open Geospatial Consortium (OGC); Board of Directors",
    "Ad-hoc group / submission team",
  ],
  "pdfa" => [
    "Liaison Working Group (LWG)",
  ],
  "plateau" => [
    "スマートシティ官民連携プラットフォーム itself",
    "一般社団法人社会基盤情報流通推進協議会 (AIGID)",
  ],
  "un" => [
    "Main Committees of the General Assembly (C.1–C.6), e.g. C.2 \"Economic and Financial Committee\", C.6 \"Sixth Committee (Legal)\"",
    "UN/CEFACT — United Nations Centre for Trade Facilitation and Electronic Business, with its Plenary and Bureau",
  ],
  "wmo" => [
    "Research Board",
    "Scientific Steering Committee (SSC-EPAC, SSC)",
  ],
}.freeze

describe Relaton::Org::Schemes do
  let(:schemes) { described_class }

  def scheme_file(scheme)
    path = File.join(Relaton::Org::Schemes::DIR, "#{scheme}.yaml")
    YAML.safe_load(File.read(path, encoding: "UTF-8"))
  end

  def research_terms(research, body)
    text = File.read(File.join(research, "#{body}.md"), encoding: "UTF-8")
    section = text[/^## 2\. Kinds of units.*?\n(.*?)^## 3\./m, 1]
    section.split("\n").filter_map do |line|
      term = line.strip.split("|")[1]&.strip
      term if research_row?(term)
    end
  end

  def research_row?(term)
    term && !term.empty? && !term.start_with?("---", "The SDO")
  end

  def row_head(term)
    text = term.delete("`").delete("**")
    cuts = [" (", ", e.g.", "; ", ": ", ", reference "]
      .filter_map do |cut|
      index = text.index(cut)
      index if index&.positive?
    end
    cuts.empty? ? text.strip : text[0...cuts.min].strip
  end

  describe "schemes" do
    it "reads the eight schemes from the data directory" do
      expect(schemes.schemes).to contain_exactly(
        :event_types, :exclusions, :functions, :identifier_schemes, :kinds,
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
      expect(schemes.concepts.size).to eq(65)
      expect(schemes.descendants("coordination")).to eq(
        %w[coordination-committee coordination-group joint-committee
           standards-coordinating-committee],
      )
      expect(schemes.family_of("reportership")).to eq("technical-bodies")
      expect(schemes.concepts).to all(satisfy { |c| schemes.family_of(c) })
    end

    it "gives the thirteen concepts of the ruling their family and duration" do
      %w[board standing-committee steering-committee management-group committee
         society].each do |concept|
        expect(schemes.family_of(concept)).to eq("governance"), concept
        expect(schemes.duration_of(concept)).to eq("standing"), concept
      end
      expect(schemes.family_of("advisory-board")).to eq("advisory-and-review")
      %w[division area standards-working-group
         domain-working-group].each do |concept|
        expect(schemes.family_of(concept)).to eq("technical-bodies"), concept
        expect(schemes.duration_of(concept)).to eq("standing"), concept
      end
      %w[laboratory office].each do |concept|
        expect(schemes.family_of(concept)).to eq("programmes"), concept
        expect(schemes.duration_of(concept)).to eq("standing"), concept
      end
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

    it "maps the local words the ruling aliases, with the word kept as data" do
      data = scheme_file(:kinds)
      aliases = data["bodies"].flat_map do |body, entries|
        entries.select { |entry| entry["alias"] }
          .map { |entry| [body, entry["alias"], entry["shared"]] }
      end
      expect(aliases.size).to eq(54)
      expect(aliases).to include(
        ["wmo", "technical-commission", "technical-committee"],
        ["ietf", "nominating-committee", "oversight-committee"],
        ["oiml", "appeals-board", "review-body"],
        ["3gpp", "sub-working group", "task-group"],
        ["jis", "plenary", "general-assembly"],
        ["cen", "technical board / programme board",
         "technical-management-board"],
      )
      aliases.each do |body, _alias, shared|
        expect(data["concepts"]).to have_key(shared), "#{body}: #{shared}"
      end
      expect(schemes.resolve(:kinds, "wmo", "Technical Commission"))
        .to eq("technical-committee")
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
      expect(mappings.size).to eq(234)
      mappings.each do |body, shared, *terms|
        expect(data["concepts"]).to have_key(shared), "#{body}: #{shared}"
        terms.each do |term|
          expect(schemes.resolve(:kinds, body, term)).to eq(shared)
        end
      end
      expect(mappings.map { |_, shared, *_| shared }.uniq.size).to eq(63)
    end
  end

  describe "exclusions" do
    it "holds the seven classes of the ruling" do
      expect(schemes.shared(:exclusions)).to eq(
        %w[posts-and-officers memberships organizations accreditation-classes
           authorities-and-operators functions-and-relations not-established],
      )
      expect(schemes.exclusion_classes.values).to all(be_a(String))
      expect(schemes.definition(:exclusions, "not-established"))
        .to eq("What a file marks as not established")
    end

    it "lists every excluded row under one of the classes" do
      data = scheme_file(:exclusions)
      entries = data["bodies"].flat_map do |body, rows|
        rows.map { |row| [body, row["term"], row["class"]] }
      end
      expect(entries.size).to eq(63)
      entries.each do |body, term, klass|
        expect(data["classes"]).to have_key(klass), "#{body}: #{term}"
        expect(schemes.exclusion(body, term)).to eq(klass)
        expect(schemes.excluded?(body, term)).to be(true)
        expect(schemes.known?(:kinds, body, term)).to be(false),
                                                      "#{body}: #{term}"
      end
      expect(schemes.exclusions("jcgm").map { |row| row["class"] })
        .to eq(%w[posts-and-officers posts-and-officers])
      expect(schemes.exclusions("iho")).to be_empty
    end

    it "keeps the IETF milestone out as no lifecycle event" do
      milestone = schemes.exclusions("ietf").find do |row|
        row["term"] == "milestone"
      end
      expect(milestone["class"]).to eq("functions-and-relations")
      expect(milestone["note"])
        .to eq("a datatracker event that is not a lifecycle event")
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

    it "maps the three values of the ruling, with the condition as data" do
      expect(schemes.resolve(:status, "ieee", "Inactive")).to eq("dormant")
      expect(schemes.resolve(:status, "gb",
                             "撤销 (revocation)")).to eq("replaced")
      expect(schemes.resolve(:status, "gb", "重新组建 (re-constitution)"))
        .to eq("active")
      revocation = scheme_file(:status)["bodies"]["gb"]
        .find { |entry| entry["term"] == "撤销 (revocation)" }
      expect(revocation["note"])
        .to include("concluded where no merger is stated")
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
        "author", "responsible", "other", "former", "drafter", "approver",
        "secretariat", "proposer", "authority", "issuer",
        "drafting-organization",
        "mirror-of", "rapporteur", "editor", "sponsor", "publisher",
        "authorizer"
      )
      expect(functions).not_to include("prime")
      expect(schemes.definition(:functions, "author"))
        .to eq("the body that adopted the document")
      expect(schemes.definition(:functions, "responsible"))
        .to include("the ITU lead study group")
      expect(schemes.resolve(:functions, "jis", "原案作成団体"))
        .to eq("drafting-organization")
      expect(schemes.resolve(:functions, "bsi", "mirror committee"))
        .to eq("mirror-of")
    end

    it "names the 3GPP prime working group and the responsible committees" do
      %w[3gpp cen csa ogc bsi itu].each do |body|
        terms = scheme_file(:functions)["bodies"][body]
          .select { |entry| entry["shared"] == "responsible" }
          .map { |entry| entry["term"] }
        expect(terms).not_to be_empty, body
        terms.each do |term|
          expect(schemes.resolve(:functions, body, term)).to eq("responsible")
        end
      end
      expect(schemes.resolve(:functions, "3gpp",
                             "WG prime")).to eq("responsible")
      expect(schemes.resolve(:functions, "itu", "Lead study group"))
        .to eq("responsible")
    end

    it "maps drafting, deliberation and sponsorship to their functions" do
      expect(schemes.resolve(:functions, "cen", "drafted-by")).to eq("drafter")
      expect(schemes.resolve(:functions, "gb", "起草单位")).to eq("drafter")
      expect(schemes.resolve(:functions, "jis", "調査審議 (deliberation)"))
        .to eq("approver")
      expect(schemes.resolve(:functions, "ieee", "Sponsor")).to eq("sponsor")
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
           replacement state-change],
      )
      expect(schemes.resolve(:event_types, "iec", "transfer of documents"))
        .to eq("transfer-of-work")
      expect(schemes.resolve(:event_types, "ieee",
                             "change of Standards Committee"))
        .to eq("reparenting")
      expect(schemes.resolve(:event_types, "bipm",
                             "renaming")).to eq("renaming")
      expect(schemes.resolve(:event_types, "ietf", "changed_state"))
        .to eq("state-change")
      expect(schemes.resolve(:event_types, "jcgm", "responsibility transfer"))
        .to eq("transfer-of-work")
      expect(schemes.resolve(:event_types, "gb", "re-constitution (重新组建)"))
        .to eq("formation")
      changed_state = scheme_file(:event_types)["bodies"]["ietf"]
        .find { |entry| entry["term"] == "changed_state" }
      expect(changed_state["note"])
        .to eq("the target status is stated on the event")
    end

    it "maps the liaison types the bodies name" do
      expect(schemes.shared(:liaison_types)).to eq(
        %w[iso-a iso-b iso-c iso-d ietf-liaison organizational-liaison
           committee organizational joint],
      )
      expect(schemes.resolve(:liaison_types, "iec",
                             "category A")).to eq("iso-a")
      expect(schemes.resolve(:liaison_types, "calconnect",
                             "Category A Liaison"))
        .to eq("iso-a")
      expect(schemes.resolve(:liaison_types, "iso", "committeeLiaisons"))
        .to eq("committee")
      expect(schemes.resolve(:liaison_types, "iso", "organizationLiaisons"))
        .to eq("organizational")
      %w[bipm jcgm iho].each do |body|
        joint = scheme_file(:liaison_types)["bodies"][body]
          .select { |entry| entry["shared"] == "joint" }.map { |e| e["term"] }
        expect(joint.size).to eq(1), body
        expect(schemes.resolve(:liaison_types, body,
                               joint.first)).to eq("joint")
      end
      %w[formal\ liaison informal\ partnership
         reciprocal\ membership\ agreement]
        .each do |term|
        expect(schemes.resolve(:liaison_types, "calconnect",
                               term)).to eq("joint")
      end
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
      expect(diagnostic.version).to eq(2)
      expect(diagnostic.source).to eq("relaton/org/schemes/kinds.yaml")
      expect(diagnostic.to_s).to eq(
        "kinds v2 (relaton/org/schemes/kinds.yaml): itu has no shared value " \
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
        "status v2 (relaton/org/schemes/status.yaml): acme has no shared " \
        'value for "Active"',
      )
    end

    it "raises for a scheme that does not exist" do
      expect { schemes.version(:colours) }.to raise_error(KeyError)
    end
  end

  describe "the section 2 tables of the research files" do
    let(:research) do
      ENV.fetch("ORG_UNITS_RESEARCH", "/tmp/org-units-research-read")
    end

    it "accounts for every row once: a concept, or an exclusion, never both" do
      skip "no research clone at #{research}" unless File.directory?(research)

      accounted = 0
      RESEARCH_BODIES.each do |body|
        pending = PENDING_ROWS.fetch(body, [])
        research_terms(research, body).each do |term|
          next if pending.include?(term)

          row = row_head(term)
          where = "#{body}: #{term}"
          resolved = schemes.known?(:kinds, body, row)
          excluded = schemes.excluded?(body, row)
          expect(resolved || excluded).to be(true), where
          expect(resolved && excluded).to be(false), "#{where} is both"
          accounted += 1
        end
      end
      expect(accounted).to eq(294)
    end

    it "names a pending row for every entry of the pending list" do
      skip "no research clone at #{research}" unless File.directory?(research)

      PENDING_ROWS.each do |body, terms|
        rows = research_terms(research, body)
        terms.each { |term| expect(rows).to include(term), body }
      end
      expect(PENDING_ROWS.values.sum(&:size)).to eq(16)
    end
  end
end
