require_relative "logger"
require_relative "context"
require_relative "diagnostics"
require "forwardable"
require "bibtex"
require "iso639"
require "rfcxml"
require_relative "core"
require "yeptris"
require_relative "yaml_engine"
require_relative "version"
require_relative "bib/util"
require_relative "bib/sanitizer"
require_relative "bib/namespace_helper"
require_relative "bib/item_data"
require_relative "bib/model/item"
require_relative "bib/model/item_base"
require_relative "bib/model/bibitem_shared"
require_relative "bib/model/bibdata_shared"
require_relative "bib/model/bibitem"
require_relative "bib/model/bibdata"
require_relative "bib/converter/bibxml"
require_relative "bib/converter/bibtex"
require_relative "bib/converter/asciibib"

# iso639 keeps its seven lookup tables in plain mutable Hashes, which a
# non-main Ractor cannot read: `Iso639[code]` — the language lookup of the CSL
# and BibTeX converters (bib/converter/csl/from_csl.rb,
# bib/converter/bibtex/from_bibtex.rb) — then raises Ractor::IsolationError.
# Make them shareable once at load, the way lib/relaton/logger.rb does the
# stdlib's severity table, so the lookup answers in any Ractor.
if defined?(::Ractor)
  %i[LanguagesByAlpha2 LanguagesByAlpha3 LanguagesByAlpha3Bibliographic
     LanguagesByAlpha3Terminology LanguagesByEnglishName
     LanguagesByFrenchName LanguagesByName].each do |name|
    table = Iso639.const_get(name)
    ::Ractor.make_shareable table unless ::Ractor.shareable?(table)
  end
end

# bibtex-ruby keeps its parser and lexer defaults in class instance variables
# that are not deep-frozen (a Hash holding an Array, and a Hash of Regexps),
# which a non-main Ractor cannot read: `BibTeX.parse` — the BibTeX converter —
# raised `Ractor::IsolationError` on `@defaults from BibTeX::Parser`
# (relaton#932), and with it the CSL/BibTeX converters could not run in a
# worker at all. The tables are read-only by construction (the parser merges
# them into per-parse options), so make them shareable once at load, the same
# treatment the iso639 tables get above.
if defined?(::Ractor)
  [BibTeX::Parser.defaults, BibTeX::Lexer.defaults, BibTeX::Lexer.patterns].each do |table|
    ::Ractor.make_shareable(table) unless ::Ractor.shareable?(table)
  end
end

module Relaton
  module Bib
    module Converter
      autoload :Ris, "relaton/bib/converter/ris"
      autoload :Endnote, "relaton/bib/converter/endnote"
      autoload :Csl, "relaton/bib/converter/csl"
      autoload :Titles, "relaton/bib/converter/titles"
    end
  end
end
require_relative "bib/model/relation"

module Relaton
  # class Error < StandardError; end

  # Deep-frozen shareable once: every Ractor reads the same table without a
  # per-Ractor file read (a frozen Hash of frozen strings is shareable).
  SCHEMA_VERSIONS = begin
    data = Yeptris::JSON.load File.read(File.join(__dir__, "bib/versions.json"))
    defined?(::Ractor) ? ::Ractor.make_shareable(data) : data.freeze
  end

  class << self
    #
    # Read schema versions from file
    #
    # @return [Hash{String=>String}] schema versions
    #
    def schema_versions
      SCHEMA_VERSIONS
    end
  end

  module Bib
    def self.grammar_hash
      # gem_path = File.expand_path "..", __dir__
      # grammars_path = File.join gem_path, "grammars", "*"
      # grammars = Dir[grammars_path].sort.map { |gp| File.read gp }.join
      Digest::MD5.hexdigest Relaton::VERSION # grammars
    end
  end
end
