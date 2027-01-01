require "digest/md5"
require "pubid"
require_relative "bib"
require_relative "index"
require_relative "shareable"
require_relative "version"

# Relaton::Aami is the AAMI (Association for the Advancement of Medical
# Instrumentation) flavor.
#
# AAMI deposits its publications with Crossref under prefix `10.2345`, typed
# `book` (358 deposits at the 2026-12-26 count): 303 of them are the standards,
# technical information reports and consensus reports AAMI publishes, and 55 are
# the guides and monographs it sells beside them — which carry no designation and
# are not this dataset's documents. A deposit's title states the designation in
# front of its own title (`AAMI TIR97:2019; …`), the way AAMI prints it, with the
# co-publishers of an adoption (`ANSI/AAMI/IEC TIR80001-2-2:2012`, `ANSI/AAMI/UL
# 2800-1-3:2022`) whole.
#
# The store (store.aami.org) is a Salesforce Experience Cloud application whose
# sitemap names eighteen application routes and no product, so the deposit is the
# readable catalogue. See docs/aami.md.
module Relaton
  module Aami
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206).
    PAGES_URL = "https://relaton.github.io/relaton-data-aami/".freeze
    # Where the documents the index names are read from.
    ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-aami/main/".freeze

    # Publications AAMI sells that are not designations (relaton-data-aami#1):
    # the QMS compendium, a book whose title's own semicolon the adapter read as
    # the designation separator. The machine index leaves it out silently, as
    # the BSI catalogue products ({Relaton::Bsi::INDEX_EXCEPTIONS}).
    INDEX_EXCEPTIONS = Relaton::Shareable.deep_freeze([
      "The Quality Management System Compendium",
    ])

    # The curated non-designation docids the machine index leaves out without
    # reporting them (see {INDEX_EXCEPTIONS}).
    # @return [Array<String>]
    def self.index_exceptions
      INDEX_EXCEPTIONS
    end

    autoload :Util,         "relaton/aami/util"
    autoload :Designation,  "relaton/aami/designation"
    autoload :Parser,       "relaton/aami/parser"
    autoload :ItemData,     "relaton/aami/item_data"
    autoload :Item,         "relaton/aami/item"
    autoload :Bibitem,      "relaton/aami/bibitem"
    autoload :Bibdata,      "relaton/aami/bibdata"
    autoload :Bibliography, "relaton/aami/bibliography"
    autoload :Processor,    "relaton/aami/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
