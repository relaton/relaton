require "digest/md5"
require "pubid"
require_relative "bib"
require_relative "index"
require_relative "shareable"
require_relative "version"

# Relaton::Astm is the ASTM International flavor.
#
# ASTM deposits every standard with a DOI under Crossref prefix `10.1520`
# (type `standard`, about 110k works at the 2026-12-26 count), so the flavor's
# dataset is that deposit set: the designation is the DOI suffix
# (`10.1520/f0136-11` is `ASTM F0136-11`), one document per designation.
# `relaton-fetch`'s `astm` adapter crawls the walk into `relaton-data-astm`
# with a pubid `index-v2`, and {Relaton::Astm::Bibliography} reads that index.
#
# The store (store.astm.org) is a Magento instance whose `robots.txt` answers
# `Crawl-delay: 5` and whose public catalogue is a GraphQL endpoint behind it;
# the Crossref deposit is the documented source because it is the one the
# publisher maintains as data. See docs/astm.md.
module Relaton
  module Astm
    INDEXFILE = "index-v2".freeze
    # The machine index on the data repo's Pages site (relaton#206).
    PAGES_URL = "https://relaton.github.io/relaton-data-astm/".freeze
    # Where the documents the index names are read from.
    ENDPOINT = "https://raw.githubusercontent.com/relaton/relaton-data-astm/main/".freeze

    # Deposits that are not standard designations (relaton-data-astm#1): the
    # DS67D handbook's front matter, which the crawler read as the designation
    # `ASTM MNLDS67D2016FM`. The machine index leaves them out silently, as
    # the BSI catalogue products ({Relaton::Bsi::INDEX_EXCEPTIONS}); the record
    # stays in data/ while from_doi skips the deposit on the next crawl.
    INDEX_EXCEPTIONS = Relaton::Shareable.deep_freeze([
      "ASTM MNLDS67D2016FM",
    ])

    # The curated non-designation docids the machine index leaves out without
    # reporting them (see {INDEX_EXCEPTIONS}).
    # @return [Array<String>]
    def self.index_exceptions
      INDEX_EXCEPTIONS
    end

    autoload :Util,         "relaton/astm/util"
    autoload :Designation,  "relaton/astm/designation"
    autoload :Parser,       "relaton/astm/parser"
    autoload :ItemData,     "relaton/astm/item_data"
    autoload :Item,         "relaton/astm/item"
    autoload :Bibitem,      "relaton/astm/bibitem"
    autoload :Bibdata,      "relaton/astm/bibdata"
    autoload :Bibliography, "relaton/astm/bibliography"
    autoload :Processor,    "relaton/astm/processor"

    # Returns hash of XML grammar
    # @return [String]
    def self.grammar_hash
      Digest::MD5.hexdigest Relaton::VERSION
    end
  end
end
