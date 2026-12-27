require "digest/md5"
require "pubid"
require_relative "bib"
require_relative "index"
require_relative "version"

# Relaton::Amca is the AMCA (Air Movement and Control Association International)
# flavor.
#
# AMCA publishes its catalogue as its own sitemap: 46 documents under
# `https://www.amca.org/publish/publications-and-standards/` at the 2026-12-27
# count — the standards (`AMCA Standard 803-26`), the ANSI-approved standards
# (`ANSI/AMCA Standard 208-18`), the 99-series standards handbook, and the
# application manuals and program documents it publishes as publications
# (`AMCA Publication 200-95 (R2011)`). Each document's page states its
# designation and title in the page heading and its abstract in the page
# description. There is no Crossref source: AMCA deposits no DOIs. See
# docs/amca.md.
#
# `relaton-fetch`'s `amca` adapter walks that sitemap into `relaton-data-amca`
# with a pubid `index-v2`, and {Relaton::Amca::Bibliography} reads that index.
module Relaton
  module Amca
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206).
    PAGES_URL = "https://relaton.github.io/relaton-data-amca/".freeze
    # Where the documents the index names are read from.
    ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-amca/main/".freeze

    autoload :Util,         "relaton/amca/util"
    autoload :Designation,  "relaton/amca/designation"
    autoload :Parser,       "relaton/amca/parser"
    autoload :ItemData,     "relaton/amca/item_data"
    autoload :Item,         "relaton/amca/item"
    autoload :Bibitem,      "relaton/amca/bibitem"
    autoload :Bibdata,      "relaton/amca/bibdata"
    autoload :Bibliography, "relaton/amca/bibliography"
    autoload :Processor,    "relaton/amca/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
