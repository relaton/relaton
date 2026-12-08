# frozen_string_literal: true

require "tmpdir"
require "fileutils"

RSpec.describe Relaton::VProfile::Validator do
  subject(:validator) { described_class.validate(root) }

  let(:root) { Dir.mktmpdir }

  let(:org_context) do
    "https://vprofile.org/jsonld/profile/organization"
  end

  let(:valid_doc) do
    <<~JSON
      {
        "@context": "#{org_context}",
        "@id": "https://relaton.example.org/orgs/iso",
        "information": [
          {"@type": "OrganizationalInformation",
           "name": "International Organization for Standardization",
           "validity": {"@type": "Validity", "validFrom": "1947-02-23"}}
        ]
      }
    JSON
  end

  let(:child_doc) do
    <<~JSON
      {
        "@context": "#{org_context}",
        "@id": "https://relaton.example.org/units/iso/tc1",
        "parentOrganization": ["https://relaton.example.org/orgs/iso"],
        "information": [
          {"@type": "OrganizationalInformation",
           "name": "ISO/TC 1",
           "validity": {"@type": "Validity", "validFrom": "1947-02-23"}}
        ]
      }
    JSON
  end

  let(:manifest) do
    <<~JSON
      {
        "@context": "https://relaton.org/jsonld/manifest",
        "@id": "https://relaton.example.org/manifest",
        "generated_by": {"relaton": "#{Relaton::VERSION}", "at": "2026-12-08T00:00:00Z"},
        "documents": 2
      }
    JSON
  end

  def write(path, content)
    full = File.join(root, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end

  after { FileUtils.remove_entry(root) }

  describe ".validate" do
    it "accepts a directory whose documents resolve and whose manifest counts them" do
      write("iso/main.jsonld", valid_doc)
      write("iso/tc1.jsonld", child_doc)
      write("MANIFEST.jsonld", manifest)

      expect(validator).to be_ok
      expect(validator.report.last).to eq("Valid: 0 errors")
    end

    it "reports a document that is not valid JSON" do
      write("iso/main.jsonld", "{ not json")

      expect(validator.errors).to include(
        hash_including(path: "iso/main.jsonld", check: "json")
      )
    end

    it "reports a document whose context the validator does not know" do
      write("iso/main.jsonld", valid_doc.sub(org_context, "https://elsewhere.example.org/x"))

      expect(validator.errors).to include(
        hash_including(path: "iso/main.jsonld", check: "context")
      )
    end

    it "reports a document that states no identifier" do
      write("iso/main.jsonld", valid_doc.sub(/"@id":.*,\n/, ""))

      expect(validator.errors).to include(
        hash_including(path: "iso/main.jsonld", check: "identifier")
      )
    end

    it "reports an identifier stated by two documents" do
      write("iso/main.jsonld", valid_doc)
      write("iso/copy.jsonld", valid_doc)

      expect(validator.errors).to include(
        hash_including(path: "iso/main.jsonld", check: "identifier",
                       message: a_string_including("already stated by iso/copy.jsonld"))
      )
    end

    it "reports a parent the directory does not hold" do
      write("iso/tc1.jsonld", child_doc)

      expect(validator.errors).to include(
        hash_including(path: "iso/tc1.jsonld", check: "parent",
                       message: a_string_including("is not held"))
      )
    end

    it "reports a successor the directory does not hold" do
      write("iso/main.jsonld", valid_doc.sub(
        '"@id": "https://relaton.example.org/orgs/iso",',
        %("@id": "https://relaton.example.org/orgs/iso",
          "relaton:successor": ["https://relaton.example.org/orgs/nist"],)
      ))

      expect(validator.errors).to include(
        hash_including(path: "iso/main.jsonld", check: "successor")
      )
    end

    it "accepts an identifier whose path carries IRI characters" do
      write("iso/main.jsonld", valid_doc.sub(
        "https://relaton.example.org/orgs/iso",
        "https://relaton.example.org/orgs/国際標準化機構"
      ))

      expect(validator.errors).not_to include(
        hash_including(check: "identifier")
      )
    end

    it "reports a cycle of the parents" do
      write("iso/tc1.jsonld", child_doc)
      write("iso/main.jsonld", valid_doc.sub(
        '"@id": "https://relaton.example.org/orgs/iso",',
        %("@id": "https://relaton.example.org/orgs/iso",
          "parentOrganization": ["https://relaton.example.org/units/iso/tc1"],)
      ))

      expect(validator.errors).to include(
        hash_including(check: "cycle",
                       message: a_string_including("the parents repeat"))
      )
    end

    it "reports a manifest that counts the documents wrong" do
      write("iso/main.jsonld", valid_doc)
      write("iso/tc1.jsonld", child_doc)
      write("MANIFEST.jsonld", manifest.sub('"documents": 2', '"documents": 3'))

      expect(validator.errors).to include(
        hash_including(path: "MANIFEST.jsonld", check: "manifest")
      )
    end

    it "passes a directory without a manifest" do
      write("iso/main.jsonld", valid_doc)
      write("iso/tc1.jsonld", child_doc)

      expect(validator).to be_ok
    end

    describe "person documents" do
      let(:person_context) do
        "https://vprofile.org/jsonld/profile/personalProfile"
      end

      let(:affiliation_context) do
        "https://vprofile.org/jsonld/profile/affiliation"
      end

      let(:person_doc) do
        <<~JSON
          {
            "@context": "#{person_context}",
            "@id": "https://relaton.example.org/persons/iso/jane",
            "affiliations": ["https://relaton.example.org/persons/iso/jane/affiliation/tc1"]
          }
        JSON
      end

      let(:affiliation_doc) do
        <<~JSON
          {
            "@context": "#{affiliation_context}",
            "@id": "https://relaton.example.org/persons/iso/jane/affiliation/tc1",
            "roles": ["https://relaton.example.org/persons/iso/jane/affiliation/tc1/chair"]
          }
        JSON
      end

      let(:role_doc) do
        <<~JSON
          {
            "@context": "https://vprofile.org/jsonld/profile/affiliationRole",
            "@id": "https://relaton.example.org/persons/iso/jane/affiliation/tc1/chair",
            "title": "Chair",
            "organizations": ["https://relaton.example.org/units/iso/tc1"]
          }
        JSON
      end

      it "accepts a person whose chain of roles resolves to the units" do
        write("iso/main.jsonld", valid_doc)
        write("iso/tc1.jsonld", child_doc)
        write("persons/iso/jane.jsonld", person_doc)
        write("persons/iso/jane/affiliation/tc1.jsonld", affiliation_doc)
        write("persons/iso/jane/affiliation/tc1/chair.jsonld", role_doc)

        expect(validator).to be_ok
      end

      it "reports an affiliation role the directory does not hold" do
        write("iso/main.jsonld", valid_doc)
        write("persons/iso/jane.jsonld", person_doc)
        write("persons/iso/jane/affiliation/tc1.jsonld", affiliation_doc)

        expect(validator.errors).to include(
          hash_including(path: "persons/iso/jane/affiliation/tc1.jsonld",
                         check: "roles")
        )
      end

      it "reports a person document whose context is unknown" do
        write("persons/iso/jane.jsonld",
              person_doc.sub(person_context, "https://elsewhere.example.org/x"))

        expect(validator.errors).to include(
          hash_including(path: "persons/iso/jane.jsonld", check: "context")
        )
      end
    end
  end
end
