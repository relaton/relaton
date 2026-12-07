require "json"

# The three reference instances of relaton/relaton#669, each a real document in
# the three formats the record maps. Every name and date in them is read from
# the per-body research files of relaton/org-units-research: cie.md sections 2
# and 3 for JTC 08 and its six parents, bipm.md section 4 for the renaming the
# CIPM decided in 1997, itu.md section 4 for the merger WTSA-24 decided.
INSTANCES = %w[cie-jtc-08 bipm-cctf itu-sg-21].freeze

# What each reference instance reports: nothing. The member_roles scheme holds
# the officer posts the research files name, so the BIPM President and
# Executive Secretary resolve like any other role.
REPORTED = {
  "cie-jtc-08" => [
    "status[0]: an inferred status states no valid.from: the snapshot date " \
    "belongs on the assignment",
  ],
  "bipm-cctf" => [
    "status[0]: an inferred status states no valid.from: the snapshot date " \
    "belongs on the assignment",
  ],
  "itu-sg-21" => [],
}.freeze

def read_instance(name, format)
  File.read("fixtures/#{name}.#{format}", encoding: "UTF-8")
end

def validity(from, to = nil)
  Relaton::Org::Unit::Validity.new(from: from, to: to)
end

def unit_ref(scheme: nil, notation: nil, ref: nil)
  Relaton::Org::Unit::UnitRef.new(scheme: scheme, notation: notation, ref: ref)
end

describe Relaton::Org::Unit do
  let(:cie) { described_class.from_xml(read_instance("cie-jtc-08", "xml")) }
  let(:bipm) { described_class.from_xml(read_instance("bipm-cctf", "xml")) }
  let(:itu) { described_class.from_xml(read_instance("itu-sg-21", "xml")) }

  INSTANCES.each do |name|
    it "round-trips #{name} from XML through YAML and JSON and back" do
      unit = described_class.from_xml(read_instance(name, "xml"))
      expect(unit.to_yaml).to eq(read_instance(name, "yml"))
      expect(JSON.parse(unit.to_json))
        .to eq(JSON.parse(read_instance(name, "json")))
      expect(described_class.from_yaml(unit.to_yaml).to_xml)
        .to eq(unit.to_xml)
      expect(described_class.from_json(unit.to_json).to_xml)
        .to eq(unit.to_xml)
      expect(unit.to_xml.strip).to eq(read_instance(name, "xml").strip)
    end

    it "reports what #{name} states that no scheme holds" do
      unit = described_class.from_xml(read_instance(name, "xml"))
      expect(unit.diagnostics.map(&:to_s))
        .to eq(REPORTED.fetch(name).map { |message| "#{unit.id} #{message}" })
    end
  end

  describe "the CIE record" do
    it "holds the six Divisions a joint technical committee is under" do
      expect(cie.parents.map { |parent| parent.unit.notation })
        .to eq(%w[1 2 3 4 6 8])
      expect(cie.parents.map { |parent| parent.unit.ref })
        .to all(start_with("https://relaton.org/units/cie/division/"))
      expect(cie.parents.map { |parent| parent.unit.scheme })
        .to all(eq("cie-division"))
    end

    it "keeps the notation whole and decomposes it into a path" do
      identifier = cie.identifiers.first
      expect(identifier.notation).to eq("JTC 08 (D1/D2/D3/D4/D6/D8)")
      expect(identifier.scheme).to eq("cie-jtc")
      expect(identifier.path).to eq(%w[JTC\ 08 D1 D2 D3 D4 D6 D8])
      expect(identifier.canonical).to be_nil
    end

    it "states no name, because the research establishes none" do
      expect(cie.names).to be_empty
    end

    it "records the status the register infers, and where it read it" do
      status = cie.status.first
      expect(status.status).to eq("active")
      expect(status.certainty).to eq("inferred")
      expect(status.source.feed).to eq("cie-web")
      expect(status.source.at).to eq("2026-12-05")
      expect(status.valid).to be_nil
    end

    it "names the board that forms a technical committee" do
      event = cie.events.first
      expect(event.type).to eq("formation")
      expect(event.decided_by.name).to eq("TMB")
      expect(event.date).to be_nil
      expect(event.certainty).to eq("stated")
    end
  end

  describe "the BIPM record" do
    it "holds CCDS and CCTF as two identifiers of one unit" do
      expect(bipm.identifiers.map { |i| [i.scheme, i.notation] }).to eq(
        [
          ["bipm-abbreviation", "CCDS"],
          ["bipm-abbreviation", "CCTF"],
          ["bipm-url", "https://www.bipm.org/en/committees/cc/cctf"],
        ],
      )
      expect(bipm.identifiers.map { |i| [i.valid&.from, i.valid&.to] })
        .to eq([%w[1956 1997], ["1997", nil], [nil, nil]])
      expect(bipm.identifiers.last.canonical).to be(true)
    end

    it "holds the name before the renaming and the name after it" do
      names = bipm.names.map do |name|
        [name.language, name.text, name.valid&.to]
      end
      expect(names).to eq(
        [
          ["en", "Consultative Committee for the Definition of the Second",
           "1997"],
          ["en", "Consultative Committee for Time and Frequency", nil],
          ["fr", "Comité consultatif pour la définition de la seconde", "1997"],
        ],
      )
    end

    it "carries the renaming the CIPM decided in 1997" do
      renaming = bipm.events.find { |event| event.type == "renaming" }
      expect(renaming.date).to eq("1997")
      expect(renaming.decided_by.name).to eq("CIPM")
      expect(renaming.certainty).to eq("stated")
      expect(renaming.decision).to be_nil
    end

    it "carries the formation of 1956 and the two officers of 2026" do
      formation = bipm.events.find { |event| event.type == "formation" }
      expect(formation.date).to eq("1956")
      expect(bipm.posts.map { |post| [post.role, post.holder.name] })
        .to eq([["president", "Dr N. Dimarcq"],
                ["executive-secretary", "Dr P. Tavella"]])
    end
  end

  describe "the ITU-T record" do
    it "carries the merger WTSA-24 decided and the units it concluded" do
      merger = itu.events.find { |event| event.type == "merger" }
      expect(merger.date).to eq("2024")
      expect(merger.decided_by.name).to eq("WTSA-24")
      expect(merger.predecessors.map(&:notation)).to eq(%w[SG9 SG16])
      expect(merger.predecessors.map(&:scheme)).to all(eq("itu-t-sg"))
      expect(merger.successors).to be_empty
    end

    it "states the status over the period the merger constituted it for" do
      status = itu.status.first
      expect(status.status).to eq("active")
      expect(status.period).to eq("2025-2028")
      expect(status.valid.from).to eq("2024")
      expect(status.certainty).to eq("stated")
      expect(status.source.feed).to eq("ITU-T study group pages")
    end

    it "states the parent the study group hangs under, from 2024" do
      expect(itu.parents.size).to eq(1)
      expect(itu.parents.first.unit.ref)
        .to eq("https://relaton.org/units/itu-t")
      expect(itu.parents.first.valid.from).to eq("2024")
    end
  end

  describe "a record that states a secretariat and a contact" do
    let(:generated_by) do
      Relaton::Org::Unit::GeneratedBy.new(relaton: "3.1.24", parser: "spec",
                                          at: "2026-12-05")
    end
    let(:unit) do
      described_class.new(
        id: "https://relaton.org/units/example/committee",
        generated_by: generated_by,
        secretariats: [
          Relaton::Org::Unit::Secretariat.new(
            organization: Relaton::Org::Unit::Agent.new(
              ref: "https://ror.org/00example00", name: "Example Bureau",
            ),
            valid: validity("2009-01-01"),
          ),
        ],
        contacts: [
          Relaton::Org::Unit::Contact.new(
            type: "email", value: "secretariat@example.org",
            valid: validity("2009-01-01")
          ),
        ],
      )
    end

    it "holds the organization that holds the secretariat, and since when" do
      secretariat = unit.secretariats.first
      expect(secretariat.organization.ref).to eq("https://ror.org/00example00")
      expect(secretariat.valid.from).to eq("2009-01-01")
    end

    it "holds a contact whose type is free text, and since when" do
      contact = unit.contacts.first
      expect(contact.type).to eq("email")
      expect(contact.value).to eq("secretariat@example.org")
      expect(contact.valid.from).to eq("2009-01-01")
    end

    it "reports nothing, because no scheme holds a contact type" do
      expect(unit.diagnostics).to be_empty
    end
  end

  describe "a record that states every attribute" do
    let(:generated_by) do
      Relaton::Org::Unit::GeneratedBy.new(relaton: "3.1.24", parser: "spec",
                                          at: "2026-12-05")
    end
    let(:unit) do
      described_class.new(
        id: "https://relaton.org/units/itu-t/wp/1/15",
        schema_version: described_class::SCHEMA_VERSION,
        generated_by: generated_by,
        sdo: Relaton::Org::Unit::Agent.new(ref: "https://www.itu.int",
                                           name: "ITU", abbreviation: "ITU"),
        kind: Relaton::Org::Unit::Kind.new(
          scheme: "itu", concept: "Working Party", shared: "working-party",
          duration: "standing"
        ),
        identifiers: [
          Relaton::Org::Unit::Identifier.new(
            scheme: "itu-t-wp", notation: "WP1/15", canonical: true,
            path: %w[WP1 15], valid: validity("2020")
          ),
        ],
        names: [
          Relaton::Org::Unit::Name.new(
            language: "en", script: "Latn",
            text: "Working Party 1 of Study Group 15", valid: validity("2020")
          ),
        ],
        abbreviations: [Relaton::Org::Unit::Name.new(text: "WP1/15")],
        status: [
          Relaton::Org::Unit::StatusAssignment.new(
            status: "active", period: "2022-2024",
            valid: validity("2022", "2024"),
            source: Relaton::Org::Unit::Source.new(feed: "ITU-T lists",
                                                   at: "2026-12-05"),
            certainty: "stated"
          ),
        ],
        parents: [
          Relaton::Org::Unit::Parentage.new(
            unit: unit_ref(ref: "https://relaton.org/units/itu-t/sg/15",
                           scheme: "itu-t-sg", notation: "SG15"),
            valid: validity("2020"),
          ),
          Relaton::Org::Unit::Parentage.new(
            organization: Relaton::Org::Unit::Agent.new(
              ref: "https://relaton.org/orgs/itu", abbreviation: "ITU",
            ),
          ),
        ],
        members: [
          Relaton::Org::Unit::Membership.new(
            member: Relaton::Org::Unit::Agent.new(
              ref: "https://ror.org/02abcdef45",
              name: "Example Administration",
            ),
            role: "member", period: "2022-2024",
            valid: validity("2022", "2024")
          ),
        ],
        posts: [
          Relaton::Org::Unit::Post.new(
            role: "chair",
            holder: Relaton::Org::Unit::Agent.new(name: "A. Chair"),
            term: validity("2022", "2024"), period: "2022-2024"
          ),
        ],
        liaisons: [
          Relaton::Org::Unit::Liaison.new(
            target: unit_ref(ref: "https://relaton.org/units/ieee/802"),
            type: "joint", valid: validity("2022")
          ),
        ],
        secretariats: [
          Relaton::Org::Unit::Secretariat.new(
            organization: Relaton::Org::Unit::Agent.new(name: "Example Bureau"),
            valid: validity("2022", "2024"),
          ),
        ],
        charter: Relaton::Org::Unit::Charter.new(
          document: Relaton::Org::Unit::DocumentRef.new(
            ref: "https://www.itu.int/en/ITU-T/studygroups/2022-2024/15" \
                 "/Pages/mandate.aspx",
            identifier: "ITU-T SG15 mandate",
          ),
          valid: validity("2022", "2024"),
        ),
        scope: [
          Relaton::Org::Unit::Scope.new(
            language: "en",
            text: "The transport networks of Study Group 15",
            period: "2022-2024", valid: validity("2022", "2024")
          ),
        ],
        contacts: [
          Relaton::Org::Unit::Contact.new(
            type: "email", value: "secretariat@example.org",
            valid: validity("2022", "2024")
          ),
        ],
        events: [
          Relaton::Org::Unit::Event.new(
            type: "state-change", date: "2022",
            decided_by: Relaton::Org::Unit::Agent.new(name: "TSAG"),
            decision: Relaton::Org::Unit::DocumentRef.new(
              identifier: "TSAG-2022-1",
            ),
            predecessors: [unit_ref(scheme: "itu-t-wp", notation: "Q1/15")],
            successors: [unit_ref(scheme: "itu-t-wp", notation: "WP1/16")],
            certainty: "stated"
          ),
        ],
        sources: [
          Relaton::Org::Unit::Source.new(feed: "ITU-T lists",
                                         at: "2026-12-05T12:00:00Z",
                                         sha256: "ab" * 32),
        ],
      )
    end

    it "reports nothing" do
      expect(unit.diagnostics).to be_empty
    end

    it "round-trips through XML, YAML and JSON without loss" do
      expect(described_class.from_xml(unit.to_xml).to_yaml).to eq(unit.to_yaml)
      expect(described_class.from_yaml(unit.to_yaml).to_json)
        .to eq(unit.to_json)
      expect(described_class.from_json(unit.to_json).to_xml)
        .to eq(unit.to_xml)
      expect(unit.sources.first.sha256).to eq("ab" * 32)
    end
  end

  describe "the provenance of a record" do
    let(:generated_by) do
      Relaton::Org::Unit::GeneratedBy.new(relaton: "3.1.24", parser: "spec",
                                          at: "2026-12-05")
    end

    it "states the model version, the relaton version, the parser and the " \
       "run time" do
      unit = described_class.new(
        id: "https://relaton.org/units/example/one",
        schema_version: described_class::SCHEMA_VERSION,
        generated_by: generated_by,
      )
      expect(unit.schema_version).to eq("1.0.0")
      expect([unit.generated_by.relaton, unit.generated_by.parser,
              unit.generated_by.at]).to eq(%w[3.1.24 spec 2026-12-05])
    end

    it "loads a hand-built record that states neither, with the model " \
       "version and a finding" do
      unit = described_class.from_yaml(<<~YAML)
        ---
        id: https://relaton.org/units/example/one
      YAML
      expect(unit.schema_version).to eq(described_class::SCHEMA_VERSION)
      expect(unit.generated_by).to be_nil
      expect(unit.diagnostics.map(&:to_s)).to eq(
        ["#{unit.id} generated_by: states no generated_by: the relaton " \
         "version, the parser and the run time"],
      )
    end

    it "reports an inferred status in force that states no valid.from" do
      unit = described_class.new(
        id: "https://relaton.org/units/example/one",
        generated_by: generated_by,
        status: [Relaton::Org::Unit::StatusAssignment.new(
          status: "active", certainty: "inferred",
        )],
      )
      expect(unit.diagnostics.map(&:to_s)).to eq(
        ["#{unit.id} status[0]: an inferred status states no valid.from: " \
         "the snapshot date belongs on the assignment"],
      )
    end

    it "reports an inferred status in force that states a valid.to" do
      unit = described_class.new(
        id: "https://relaton.org/units/example/one",
        generated_by: generated_by,
        status: [Relaton::Org::Unit::StatusAssignment.new(
          status: "active", certainty: "inferred", valid: validity("2025",
                                                                   "2028")
        )],
      )
      expect(unit.diagnostics.map(&:to_s)).to eq(
        ["#{unit.id} status[0]: an inferred status states a valid.to " \
         "(2028): only a stated status may end"],
      )
    end
  end

  describe "a relation" do
    let(:generated_by) do
      Relaton::Org::Unit::GeneratedBy.new(relaton: "3.1.24", parser: "spec",
                                          at: "2026-12-05")
    end
    let(:unit) do
      described_class.new(
        id: "https://relaton.org/units/bsi/b-540-8",
        schema_version: described_class::SCHEMA_VERSION,
        generated_by: generated_by,
        relations: [
          Relaton::Org::Unit::Relation.new(
            type: "mirror-of",
            unit: unit_ref(scheme: "iso-reference", notation: "ISO/TC 163"),
          ),
        ],
      )
    end

    it "round-trips through XML, YAML and JSON without loss" do
      expect(described_class.from_xml(unit.to_xml).to_yaml).to eq(unit.to_yaml)
      expect(described_class.from_yaml(unit.to_yaml).to_json)
        .to eq(unit.to_json)
      expect(described_class.from_json(unit.to_json).to_xml)
        .to eq(unit.to_xml)
      expect(unit.relations.map(&:type)).to eq(["mirror-of"])
    end

    it "reports a relation whose type no function holds" do
      unit.relations = [
        Relaton::Org::Unit::Relation.new(
          type: "class-e",
          unit: unit_ref(scheme: "iso-reference", notation: "ISO/TC 163"),
        ),
      ]
      expect(unit.diagnostics.map(&:to_s)).to eq(
        ["#{unit.id} relations[0]: \"class-e\" is not a shared value of " \
         "functions v#{Relaton::Org::Schemes.version(:functions)}"],
      )
    end
  end

  describe "the report of a record" do
    let(:id) { "https://relaton.org/units/iso/tc/1" }
    let(:generated_by) do
      Relaton::Org::Unit::GeneratedBy.new(relaton: "3.1.24", parser: "spec",
                                          at: "2026-12-05")
    end

    def kind_of(concept:, shared:, duration: "standing")
      Relaton::Org::Unit::Kind.new(
        scheme: "iso", concept: concept, shared: shared, duration: duration,
      )
    end

    it "reports a kind that is not a concept of the body's kinds" do
      unit = described_class.new(
        id: id, generated_by: generated_by,
        kind: kind_of(concept: "Working Party",
                      shared: "working-party")
      )
      finding = unit.diagnostics.first
      expect(finding.at).to eq("#{id} kind.concept")
      expect(finding.message)
        .to eq("kinds v#{Relaton::Org::Schemes.version(:kinds)} " \
               "(relaton/org/schemes/kinds.yaml): iso has no shared value " \
               "for \"Working Party\" at #{id}")
    end

    it "reports a shared concept the kinds scheme does not hold" do
      unit = described_class.new(
        id: id,
        generated_by: generated_by,
        kind: kind_of(concept: "Technical Committee",
                      shared: "sub-subcommittee"),
      )
      expect(unit.diagnostics.map(&:to_s))
        .to eq([
                 "#{id} kind.shared: the iso kinds map " \
                 "\"Technical Committee\" to \"technical-committee\", " \
                 "not \"sub-subcommittee\"",
                 "#{id} kind.shared: \"sub-subcommittee\" is not a shared " \
                 "value of kinds v#{Relaton::Org::Schemes.version(:kinds)}",
               ])
    end

    it "reports a shared concept the body's term does not map to" do
      unit = described_class.new(
        id: id,
        generated_by: generated_by,
        kind: kind_of(concept: "Technical Committee", shared: "working-group"),
      )
      expect(unit.diagnostics.map(&:to_s))
        .to eq(["#{id} kind.shared: the iso kinds map " \
                "\"Technical Committee\" to \"technical-committee\", " \
                "not \"working-group\""])
    end

    it "reports a duration the kinds scheme does not hold" do
      unit = described_class.new(
        id: id,
        generated_by: generated_by,
        kind: kind_of(concept: "Technical Committee",
                      shared: "technical-committee", duration: "eternal"),
      )
      expect(unit.diagnostics.map(&:to_s))
        .to eq(["#{id} kind.duration: \"eternal\" is not a shared value of " \
                "kinds v#{Relaton::Org::Schemes.version(:kinds)}"])
    end

    it "reports a status that is not a shared status, and where it sits" do
      unit = described_class.new(
        id: id,
        generated_by: generated_by,
        status: [
          Relaton::Org::Unit::StatusAssignment.new(status: "active"),
          Relaton::Org::Unit::StatusAssignment.new(status: "disbanded"),
        ],
      )
      expect(unit.diagnostics.map(&:to_s))
        .to eq(["#{id} status[1]: \"disbanded\" is not a shared value of " \
                "status v#{Relaton::Org::Schemes.version(:status)}"])
    end

    it "reports a parentage that states neither a unit nor an organization" do
      unit = described_class.new(
        id: id,
        generated_by: generated_by,
        parents: [Relaton::Org::Unit::Parentage.new(valid: validity("2020"))],
      )
      expect(unit.diagnostics.map(&:to_s))
        .to eq(["#{id} parents[0]: states neither a unit nor an organization"])
    end

    it "reports a parentage that states both a unit and an organization" do
      unit = described_class.new(
        id: id,
        generated_by: generated_by,
        parents: [
          Relaton::Org::Unit::Parentage.new(
            unit: unit_ref(ref: "https://relaton.org/units/iso/45020"),
            organization: Relaton::Org::Unit::Agent.new(
              ref: "https://relaton.org/orgs/iec", abbreviation: "IEC",
            ),
          ),
        ],
      )
      expect(unit.diagnostics.map(&:to_s))
        .to eq(["#{id} parents[0]: states both a unit and an organization"])
    end

    it "reports a role, an event type and a liaison type no scheme holds" do
      unit = described_class.new(
        id: id,
        generated_by: generated_by,
        members: [Relaton::Org::Unit::Membership.new(role: "co-ordinator")],
        posts: [Relaton::Org::Unit::Post.new(role: "Project Leader")],
        events: [Relaton::Org::Unit::Event.new(type: "milestone")],
        liaisons: [Relaton::Org::Unit::Liaison.new(type: "class-e")],
      )
      expect(unit.diagnostics.map(&:at))
        .to eq(["#{id} members[0]", "#{id} posts[0]", "#{id} events[0]",
                "#{id} liaisons[0]"])
      expect(unit.diagnostics.map(&:message))
        .to eq([
                 "\"co-ordinator\" is not a shared value of member_roles " \
                 "v#{Relaton::Org::Schemes.version(:member_roles)}",
                 "\"Project Leader\" is not a shared value of member_roles " \
                 "v#{Relaton::Org::Schemes.version(:member_roles)}",
                 "\"milestone\" is not a shared value of event_types " \
                 "v#{Relaton::Org::Schemes.version(:event_types)}",
                 "\"class-e\" is not a shared value of liaison_types " \
                 "v#{Relaton::Org::Schemes.version(:liaison_types)}",
               ])
    end

    # A record states the shared value and never the word its own body uses: the
    # word belongs to the scheme, which maps it, and not to the record
    it "reports the one post of two that states a body word for its role" do
      unit = described_class.new(
        id: id,
        generated_by: generated_by,
        posts: [
          Relaton::Org::Unit::Post.new(role: "manager"),
          Relaton::Org::Unit::Post.new(role: "Project Leader"),
        ],
      )
      expect(unit.diagnostics.map(&:to_s))
        .to eq(["#{id} posts[1]: \"Project Leader\" is not a shared value of " \
                "member_roles v#{Relaton::Org::Schemes.version(:member_roles)}"])
      expect(Relaton::Org::Schemes.resolve(:member_roles, "cen",
                                           "Project Leader")).to eq("manager")
    end

    it "raises every finding of a record together" do
      unit = described_class.new(
        id: id,
        generated_by: generated_by,
        status: [Relaton::Org::Unit::StatusAssignment.new(status: "disbanded")],
      )
      expect { unit.validate! }
        .to raise_error(Relaton::Org::Error, /status\[0\]: "disbanded"/)
    end

    it "returns the record from validate when it reports nothing" do
      expect(itu.validate!).to equal(itu)
    end
  end
end
