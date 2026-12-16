# frozen_string_literal: true

require "pubid"
require_relative "bib"
require_relative "index"
require_relative "version"

# Relaton::Bsh is the Bundesamt für Seeschifffahrt und Hydrographie
# flavor of the unified relaton gem. Its documents are the BSH nautical
# publications identified by the BSH-Nr. ("BSH 20061"), keyed by
# Pubid::Bsh and stored in relaton-data-bsh.
module Relaton
  module Bsh
    INDEXFILE = "index-v2".freeze

    ENDPOINT = "https://raw.githubusercontent.com/metanorma/relaton-data-bsh/main/".freeze

    class Error < StandardError; end

    autoload :Docidentifier, "relaton/bsh/docidentifier"
    autoload :Ext,           "relaton/bsh/ext"
    autoload :ItemData,      "relaton/bsh/item_data"
    autoload :Item,          "relaton/bsh/item"
    autoload :Bibitem,       "relaton/bsh/bibitem"
    autoload :Bibdata,       "relaton/bsh/bibdata"
    autoload :Util,          "relaton/bsh/util"
    autoload :Bibliography,  "relaton/bsh/bibliography"
    autoload :Processor,     "relaton/bsh/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
