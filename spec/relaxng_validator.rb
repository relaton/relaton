# frozen_string_literal: true

require "leptris"
require "leptris/xml/relaxng"

# RelaxNG validation for the flavor suites, on leptris — replaces the
# Java-based Jing gem (the last Java dependency of the test env).
# Jing's duck: compile the schema once, validate many documents.
class Relaxng
  # The grammar file a suite's relative path names. When RELATON_GRAMMAR_DIR
  # is set, the file is read from that directory instead: the nightly job
  # compiles relaton-models main there and runs the suites against it
  # (relaton/relaton#891).
  #
  # @param path [String] a grammar path, e.g. "../../grammar/biblio-compile.rng"
  # @return [String]
  def self.grammar_path(path)
    dir = ENV["RELATON_GRAMMAR_DIR"].to_s.strip
    return path if dir.empty?

    File.join(dir, File.basename(path))
  end

  # @param path [String] the (compile) grammar path; `<include>` chains
  #   resolve relative to the grammar file, as Jing resolved them
  def initialize(path)
    @schema = Leptris::XML::RelaxNG.parse_file self.class.grammar_path(path)
  end

  # @param file [String] a document path or XML text
  # @return [Array<Hash>] `[{ line:, column:, message: }]`, empty when valid
  def validate(file)
    xml = File.exist?(file.to_s) ? File.read(file) : file.to_s
    @schema.validate_errors Leptris::XML.parse(xml)
  end
end
