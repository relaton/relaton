require_relative "logger"
require_relative "ractor_support"
require "forwardable"
# require "htmlentities"
require "bibtex"
require "iso639"
require "rfcxml"
require_relative "core"
require "yeptris"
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

  class << self
    #
    # Read schema versions from file
    #
    # @return [Hash{String=>String}] schema versions
    #
    def schema_versions
      # Per-Ractor: a class variable cannot be accessed from non-main
      # Ractors (Ractor::IsolationError). Stdlib JSON (unlike the
      # Yeptris native parser) is usable in a non-main Ractor.
      Relaton::RactorSupport.fetch(:schema_versions) do
        require "json"
        JSON.parse File.read(File.join(__dir__, "bib/versions.json"))
      end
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
