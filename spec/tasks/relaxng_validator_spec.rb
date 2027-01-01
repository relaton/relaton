# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require_relative "../relaxng_validator"

RSpec.describe Relaxng do
  around do |example|
    original = ENV["RELATON_GRAMMAR_DIR"]
    example.run
  ensure
    ENV["RELATON_GRAMMAR_DIR"] = original
  end

  def write_file(path, content)
    FileUtils.mkdir_p File.dirname(path)
    File.write path, content
  end

  let(:grammar) do
    <<~RNG
      <grammar xmlns="http://relaxng.org/ns/structure/1.0">
        <start>
          <element name="a"><empty/></element>
        </start>
      </grammar>
    RNG
  end

  describe ".grammar_path" do
    it "keeps the suite's relative path when the variable is unset" do
      ENV.delete "RELATON_GRAMMAR_DIR"
      expect(described_class.grammar_path("../../grammar/biblio-compile.rng"))
        .to eq "../../grammar/biblio-compile.rng"
    end

    it "reads the file from RELATON_GRAMMAR_DIR when it is set" do
      ENV["RELATON_GRAMMAR_DIR"] = "/compiled/upstream"
      expect(described_class.grammar_path("../../grammar/biblio-compile.rng"))
        .to eq "/compiled/upstream/biblio-compile.rng"
    end

    it "ignores a blank value" do
      ENV["RELATON_GRAMMAR_DIR"] = "  "
      expect(described_class.grammar_path("../../grammar/biblio-compile.rng"))
        .to eq "../../grammar/biblio-compile.rng"
    end
  end

  describe "#initialize" do
    it "validates against the grammar RELATON_GRAMMAR_DIR names" do
      Dir.mktmpdir do |dir|
        write_file File.join(dir, "biblio-compile.rng"), grammar
        ENV["RELATON_GRAMMAR_DIR"] = dir
        schema = described_class.new "../../grammar/biblio-compile.rng"

        expect(schema.validate("<a/>")).to eq []
        expect(schema.validate("<b/>")).not_to be_empty
      end
    end
  end
end
