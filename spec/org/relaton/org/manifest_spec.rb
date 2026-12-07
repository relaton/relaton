# frozen_string_literal: true

require "json"
require "tmpdir"
require "yaml"

# The register surface a consumer can pin (the critique's D8 and D9): one
# MANIFEST.yaml, one entry per register directory, and the coverage of the
# register against the bodies the research repository declares itself.
RSpec.describe Relaton::Org::Manifest do
  it "writes one entry per register directory with the record count, the " \
     "feed, the fetch time, the relaton commit, the model version and the " \
     "vocabulary versions" do
    Dir.mktmpdir do |dir|
      Dir.mktmpdir do |research|
        File.write(File.join(research, "bodies.yaml"),
                   YAML.dump("bodies" => %w[iso ietf]))
        %w[iso.md ietf.md].each do |name|
          File.write(File.join(research, name), "# a body\n")
        end
        # The files the declaration does not name are no body's file, and
        # are counted by nothing here
        %w[README.md CRITIQUE.md TEMPLATE.md].each do |name|
          File.write(File.join(research, name), "# housekeeping\n")
        end
        %w[iso itu-t readings].each { |name| Dir.mkdir(File.join(dir, name)) }
        File.write(File.join(dir, "iso", "tc-1.yaml"),
                   built_register.fetch("iso-tc-1"))
        File.write(File.join(dir, "itu-t", "sg-21.yaml"),
                   built_register.fetch("itu-sg-21.yaml"))
        File.write(File.join(dir, "itu-t", ".set_aside.json"),
                   JSON.generate("count" => 50))

        path = described_class.write(dir, research: research,
                                          commit: "abc123")
        manifest = YAML.load_file(path)

        expect(manifest.dig("generated_by", "commit")).to eq("abc123")
        expect(manifest.dig("generated_by", "relaton")).to eq(Relaton::VERSION)
        expect(manifest["model_version"])
          .to eq(Relaton::Org::Unit::SCHEMA_VERSION)
        expect(manifest["vocabularies"]).to eq(
          Relaton::Org::Schemes.schemes.sort.to_h do |scheme|
            [scheme.to_s, Relaton::Org::Schemes.version(scheme)]
          end,
        )

        entries = manifest["registers"]
        expect(entries.map { |entry| entry["dir"] }).to eq(%w[iso itu-t])
        iso = entries.first
        expect(iso["records"]).to eq(1)
        expect(iso["feed"]).to eq("iso-open-data")
        expect(iso["fetched_at"]).to eq("2026-12-06")
        expect(iso["relaton_commit"]).to eq("abc123")
        expect(iso["model_version"]).to eq(Relaton::Org::Unit::SCHEMA_VERSION)
        expect(iso["set_aside"]).to be_nil
        expect(entries.last["set_aside"]).to eq("count" => 50)

        expect(manifest.dig("coverage", "bodies")).to eq(%w[iso itu-t])
        expect(manifest.dig("coverage", "research_bodies"))
          .to eq(%w[ietf iso])
        expect(manifest.dig("coverage", "missing")).to eq(["ietf"])
      end
    end
  end

  it "states no coverage against a research list it is not given" do
    Dir.mktmpdir do |dir|
      Dir.mkdir(File.join(dir, "iso"))
      File.write(File.join(dir, "iso", "tc-1.yaml"),
                 built_register.fetch("iso-tc-1"))

      manifest = described_class.build(dir, commit: "abc123")
      expect(manifest["coverage"]).to eq("bodies" => ["iso"])
    end
  end

  it "refuses a research checkout that declares no bodies" do
    Dir.mktmpdir do |dir|
      Dir.mktmpdir do |research|
        expect { described_class.build(dir, research: research, commit: "a") }
          .to raise_error(Relaton::Org::Error, %r{states its bodies in})
      end
    end
  end

  it "refuses a declaration that names a body the checkout holds no " \
     "file for" do
    Dir.mktmpdir do |dir|
      Dir.mktmpdir do |research|
        File.write(File.join(research, "bodies.yaml"),
                   YAML.dump("bodies" => %w[iso ietf]))
        File.write(File.join(research, "iso.md"), "# a body\n")

        expect { described_class.build(dir, research: research, commit: "a") }
          .to raise_error(Relaton::Org::Error,
                          /declares ietf and holds no file/)
      end
    end
  end
end
