require "yaml"

RESEARCH_BODIES = %w[
  3gpp bipm bsi calconnect cen cie csa dsa elf enosema evs gb iala iec ieee
  ietf iho iso itu jcgm jis m3aawg mbxif nist ogc oiml pdfa plateau ribose swf
  un wmo
].freeze

# Section 2 rows that are compound and are split at their own separators, as the
# rulings of relaton/relaton#661 place their parts; every other row is one part,
# its head. The keys are the words of the files, kept verbatim.
# rubocop:disable-next Layout/LineLength
COMPOUND_ROWS = {
  ["iec", "Project team (PT), maintenance team (MT)"] => %w[Project\ team
                                                            maintenance\ team],
  ["itu",
   "Task Group (TG), e.g. TG 1/5; Joint Task Group (JTG), e.g. JTG 1-6-8-9"] =>
    %w[Task\ Group Joint\ Task\ Group],
  ["un", "Working Party, e.g. WP.1 Road Traffic Safety, WP.5 Transport Trends and " \
         "Economics, WP.6 Regulatory Cooperation and Standardization Policies, WP.15; " \
         '"SC.1" Road Transport, "SC.2" Rail Transport'] =>
    ["Working Party", '"SC.1" Road Transport, "SC.2" Rail Transport'],
  ["cen", "Project Leader, Ad Hoc Group, Chairpersons' Advisory Group (CAG), Task Force, " \
          "Editing Committee"] => ["Project Leader", "Ad Hoc Group",
                                   "Chairpersons' Advisory Group", "Task Force",
                                   "Editing Committee"],
  ["ogc", "Open Geospatial Consortium (OGC); Board of Directors"] =>
    %w[Open\ Geospatial\ Consortium Board\ of\ Directors],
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

  def row_parts(body, term)
    COMPOUND_ROWS.fetch([body, term]) { [row_head(term)] }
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
      expect(schemes.concepts.size).to eq(67)
      expect(schemes.descendants("coordination")).to eq(
        %w[coordination-committee coordination-group joint-committee
           standards-coordinating-committee],
      )
      expect(schemes.family_of("reportership")).to eq("technical-bodies")
      expect(schemes.concepts).to all(satisfy { |c| schemes.family_of(c) })
    end

    it "states the catch-all a specific committee or board concept is " \
       "narrower than" do
      expect(schemes.broader("technical-committee")).to eq("committee")
      expect(schemes.broader("governing-board")).to eq("board")
      expect(schemes.broader("committee")).to be_nil
      expect(schemes.broader("board")).to be_nil
      expect(schemes.narrower("committee")).to match_array(
        %w[technical-committee joint-technical-committee subcommittee
           joint-subcommittee project-committee joint-project-committee
           systems-committee standards-committee coordination-committee
           joint-committee standards-coordinating-committee
           standing-committee steering-committee policy-level-committee
           oversight-committee],
      )
      expect(schemes.narrower("board")).to match_array(
        %w[governing-board technical-management-board standards-board
           architecture-board advisory-board],
      )
    end

    it "keeps every broader value a concept of the kinds scheme" do
      data = scheme_file(:kinds)
      broadened = data["concepts"].filter_map do |concept, entry|
        [concept, entry["broader"]] if entry["broader"]
      end
      expect(broadened.size).to eq(20)
      broadened.each do |concept, broader|
        expect(data["concepts"]).to have_key(broader), "#{concept}: #{broader}"
        expect(schemes.broader(concept)).to eq(broader)
      end
    end

    it "closes a concept over the concepts narrower than it" do
      expect(schemes.kind_closure("committee")).to match_array(
        ["committee", *schemes.narrower("committee")],
      )
      expect(schemes.kind_closure("board")).to match_array(
        ["board", *schemes.narrower("board")],
      )
      expect(schemes.kind_closure("technical-committee"))
        .to eq(["technical-committee"])
    end

    it "finds a term's concept by a query for the concept broader than it" do
      committee = schemes.resolve(:kinds, "iso", "Technical committee")
      expect(committee).to eq("technical-committee")
      expect(schemes.kind_closure("committee")).to include(committee)

      board = schemes.resolve(:kinds, "wmo", "Research Board")
      expect(board).to eq("advisory-board")
      expect(schemes.kind_closure("board")).to include(board)
    end

    it "answers a family with the concepts of the family, as before" do
      expect(schemes.kind_closure("coordination"))
        .to match_array(schemes.descendants("coordination"))
      expect(schemes.kind_closure("governance"))
        .to match_array(schemes.descendants("governance"))
      expect(schemes.kind_closure("governance"))
        .not_to include("technical-committee")
      expect(schemes.kind_closure("colour")).to eq([])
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
      expect(schemes.duration_of("technical-area")).to eq("standing")
      expect(schemes.duration_of("colour")).to be_nil
    end

    it "gives a term of a body the duration its row states, and the duration " \
       "of its concept where the row states none" do
      expect(schemes.duration_of_term("3gpp", "Working Group"))
        .to eq("standing")
      expect(schemes.duration_of_term("3gpp", "WG")).to eq("standing")
      expect(schemes.duration_of_term("iec", "Working group"))
        .to eq("time-bound")
      expect(schemes.duration_of_term("3gpp", "Technical Specification Group"))
        .to eq("standing")
      expect(schemes.duration_of_term("ietf", "wg")).to eq("time-bound")
      expect(schemes.duration_of("working-group")).to eq("time-bound")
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
      expect(aliases.size).to eq(69)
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
      expect(mappings.size).to eq(273)
      mappings.each do |body, shared, *terms|
        expect(data["concepts"]).to have_key(shared), "#{body}: #{shared}"
        terms.each do |term|
          expect(schemes.resolve(:kinds, body, term)).to eq(shared)
        end
      end
      expect(mappings.map { |_, shared, *_| shared }.uniq.size).to eq(66)
    end
  end

  describe "exclusions" do
    it "holds the eight classes of the ruling" do
      expect(schemes.shared(:exclusions)).to eq(
        %w[posts-and-officers memberships organizations accreditation-classes
           authorities-and-operators functions-and-relations placeholders
           not-established],
      )
      expect(schemes.exclusion_classes.values).to all(be_a(String))
      expect(schemes.definition(:exclusions, "not-established"))
        .to eq("What a file marks as not established")
      expect(schemes.definition(:exclusions, "placeholders"))
        .to eq("A record a system keeps for what is not a body")
    end

    it "lists every excluded row under one of the classes" do
      data = scheme_file(:exclusions)
      entries = data["bodies"].flat_map do |body, rows|
        rows.map { |row| [body, row["term"], row["class"]] }
      end
      expect(entries.size).to eq(68)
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
        %w[formation charter activation suspension dormancy resumption
           continuation renaming reparenting merger split transfer-of-work
           conclusion abandonment replacement state-change],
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

    it "places every part of every row in exactly one of the two lists" do
      skip "no research clone at #{research}" unless File.directory?(research)

      rows = 0
      parts = 0
      RESEARCH_BODIES.each do |body|
        research_terms(research, body).each do |term|
          rows += 1
          row_parts(body, term).each do |part|
            parts += 1
            where = "#{body}: #{part}"
            lists = [schemes.known?(:kinds, body, part),
                     schemes.excluded?(body, part)]
            expect(lists.count(true)).to eq(1), where
          end
        end
      end
      expect(rows).to eq(310)
      expect(parts).to eq(318)
    end

    it "splits the compound rows as ruled and leaves nothing pending" do
      skip "no research clone at #{research}" unless File.directory?(research)

      COMPOUND_ROWS.each do |(body, term), parts|
        expect(research_terms(research, body)).to include(term), body
        expect(row_parts(body, term)).to eq(parts), body
      end
      expect(COMPOUND_ROWS.size).to eq(5)
      expect(schemes.exclusion("cen",
                               "Project Leader")).to eq("posts-and-officers")
      expect(schemes.exclusion("ogc", "Open Geospatial Consortium"))
        .to eq("organizations")
    end

    it "places the seventeen rows of the third ruling" do
      expect(schemes.resolve(:kinds, "calconnect", "Provisional Committee"))
        .to eq("ad-hoc-group")
      expect(schemes.resolve(:kinds, "ogc", "Ad-hoc group / submission team"))
        .to eq("ad-hoc-group")
      expect(schemes.resolve(:kinds, "cen",
                             "Ad Hoc Group")).to eq("ad-hoc-group")
      expect(schemes.resolve(:kinds, "cen", "Task Force")).to eq("task-group")
      expect(schemes.resolve(:kinds, "cen", "Editing Committee"))
        .to eq("working-group")
      expect(schemes.resolve(:kinds, "csa", "Strategic Steering Committee"))
        .to eq("steering-committee")
      expect(schemes.resolve(:kinds, "ietf", "Area Group")).to eq("area")
      expect(schemes.resolve(:kinds, "ietf",
                             "Directorate (with reviews) (review)"))
        .to eq("review-body")
      expect(schemes.resolve(:kinds, "ietf", "Administrative Group"))
        .to eq("secretariat")
      expect(schemes.resolve(:kinds, "itu",
                             "Joint Task Group")).to eq("task-group")
      expect(schemes.resolve(:kinds, "ogc",
                             "Board of Directors")).to eq("board")
      expect(schemes.resolve(:kinds, "pdfa", "Liaison Working Group"))
        .to eq("working-group")
      uncefact = "UN/CEFACT — United Nations Centre for Trade Facilitation " \
                 "and Electronic Business, with its Plenary and Bureau"
      expect(schemes.resolve(:kinds, "un", uncefact)).to eq("committee")
      expect(schemes.resolve(:kinds, "wmo",
                             "Research Board")).to eq("advisory-board")
      expect(schemes.exclusion("jis", "日本産業標準調査会")).to eq("organizations")
      aigid = "一般社団法人社会基盤情報流通推進協議会"
      expect(schemes.exclusion("plateau", aigid))
        .to eq("authorities-and-operators")
    end
  end
end
