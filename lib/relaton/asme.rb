require "digest/md5"
require "pubid"
require_relative "bib"
require_relative "index"
require_relative "version"

# Relaton::Asme is the ASME (American Society of Mechanical Engineers) flavor.
#
# ASME publishes its codes and standards catalogue as a public JSON endpoint
# (`https://www.asme.org/api/products?productLine=Books&page=N`: 1,286 products
# at the 2026-12-26 count, of which 678 are codes and standards, each carrying
# its editions grouped on one product). There is no Crossref source to fall back
# on — ASME deposits 17 works of type `standard` against 274k journal and
# conference papers — so the catalogue is the dataset.
#
# `relaton-fetch`'s `asme` adapter walks the catalogue into `relaton-data-asme`
# with a pubid `index-v2`, one record per designation and edition, and
# {Relaton::Asme::Bibliography} reads that index. See docs/asme.md.
module Relaton
  module Asme
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206).
    PAGES_URL = "https://relaton.github.io/relaton-data-asme/".freeze
    # Where the documents the index names are read from.
    ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-asme/main/".freeze

    autoload :Util,         "relaton/asme/util"
    autoload :Designation,  "relaton/asme/designation"
    autoload :Parser,       "relaton/asme/parser"
    autoload :ItemData,     "relaton/asme/item_data"
    autoload :Item,         "relaton/asme/item"
    autoload :Bibitem,      "relaton/asme/bibitem"
    autoload :Bibdata,      "relaton/asme/bibdata"
    autoload :Bibliography, "relaton/asme/bibliography"
    autoload :Processor,    "relaton/asme/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
