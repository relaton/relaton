# frozen_string_literal: true

require "tmpdir"
require_relative "../../tasks/grammar_sync"

RSpec.describe GrammarSync do
  around do |example|
    Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
  end

  def write_file(path, content = "")
    FileUtils.mkdir_p File.dirname(path)
    File.write path, content
  end

  describe ".pinned_commit" do
    it "reads the commit without the line end" do
      write_file "UPSTREAM", "#{'a' * 40}\n"
      expect(described_class.pinned_commit("UPSTREAM")).to eq "a" * 40
    end

    it "rejects a value that is not a full commit SHA" do
      write_file "UPSTREAM", "main\n"
      expect { described_class.pinned_commit("UPSTREAM") }
        .to raise_error(GrammarSync::Error, /full commit SHA/)
    end
  end

  describe ".prepare_sources" do
    before do
      write_file "models/relaton/grammars/biblio.rnc"
      write_file "models/relaton/grammars/biblio-compile.rnc"
      write_file "models/iso/grammars/relaton-iso.rnc"
      write_file "models/3gpp/grammars/relaton-3gpp.rnc"
      write_file "models/citation/grammars/relaton-citation.rnc"
      write_file "models/basicdoc/grammars/basicdoc.rnc"
      write_file "models/basicdoc/grammars/basicdoc-compile.rnc"
      write_file "models/basicdoc/grammars/mathml/mathml4.rnc"
      described_class.prepare_sources("models", "build")
    end

    it "puts the grammars that include each other in one directory" do
      expect(Dir.glob("**/*.rnc", base: "build")).to contain_exactly(
        "basicdoc.rnc", "biblio.rnc", "biblio-compile.rnc",
        "mathml/mathml4.rnc", "relaton-3gpp.rnc", "relaton-3gpp-compile.rnc",
        "relaton-iso.rnc", "relaton-iso-compile.rnc"
      )
    end

    it "writes a flavor wrapper that starts at bibitem or bibdata" do
      expect(File.read("build/relaton-iso-compile.rnc")).to eq <<~RNC
        include "basicdoc.rnc"
        include "relaton-iso.rnc"
        start = bibitem | bibdata
      RNC
    end
  end

  describe ".verify_checksum" do
    it "rejects a download that is not the pinned trang" do
      expect { described_class.verify_checksum("not trang") }
        .to raise_error(GrammarSync::Error, /checksum/)
    end
  end

  describe ".run_command" do
    it "names a program that is not installed" do
      expect { described_class.run_command("no-such-program-891") }
        .to raise_error(GrammarSync::Error, /program-891 is not installed/)
    end

    it "reports the output of a program that fails" do
      expect { described_class.run_command("ruby", "-e", "abort 'broken'") }
        .to raise_error(GrammarSync::Error, /broken/)
    end

    it "keeps git out of the repository of the caller" do
      original_git_dir = ENV.fetch("GIT_DIR", nil)
      ENV["GIT_DIR"] = File.expand_path("caller")
      described_class.run_command("git", "init", "--quiet", "models")
      expect(Dir.children(".")).to contain_exactly("models")
    ensure
      ENV["GIT_DIR"] = original_git_dir
    end
  end

  describe ".capture_command" do
    it "returns the output of a program that succeeds" do
      expect(described_class.capture_command("ruby", "-e", "print 'ok'"))
        .to eq "ok"
    end

    it "reports the output of a program that fails" do
      expect { described_class.capture_command("ruby", "-e", "abort 'broken'") }
        .to raise_error(GrammarSync::Error, /broken/)
    end
  end

  describe ".generate" do
    it "writes the generated grammars into the directory and returns the " \
       "commit" do
      generated = File.expand_path("generated")
      write_file File.join(generated, "biblio.rng"), "grammar"
      allow(described_class).to receive(:with_generated_grammars)
        .and_yield(generated, "a" * 40)

      expect(described_class.generate(dir: "out")).to eq "a" * 40
      expect(File.read("out/biblio.rng")).to eq "grammar"
    end
  end

  describe ".drift" do
    before do
      write_file "generated/same.rng", "same"
      write_file "generated/edited.rng", "upstream"
      write_file "generated/new.rng"
      write_file "committed/same.rng", "same"
      write_file "committed/edited.rng", "by hand"
      write_file "committed/local.rng"
      write_file "committed/UPSTREAM"
    end

    it "lists the changed, missing and extra grammars" do
      expect(described_class.drift("generated", "committed")).to eq(
        "changed" => ["edited.rng"],
        "missing" => ["new.rng"],
        "extra" => ["local.rng"],
      )
    end

    it "is empty when the grammars are the same" do
      expect(described_class.drift("generated", "generated")).to be_empty
    end
  end

  describe ".replace_grammars" do
    it "leaves only the generated grammars and keeps the other files" do
      write_file "generated/iso.rng", "upstream"
      write_file "committed/iso.rng", "by hand"
      write_file "committed/local.rng"
      write_file "committed/UPSTREAM", "pin"
      described_class.replace_grammars("generated", "committed")
      expect(Dir.children("committed"))
        .to contain_exactly("iso.rng", "UPSTREAM")
      expect(File.read("committed/iso.rng")).to eq "upstream"
    end
  end
end
